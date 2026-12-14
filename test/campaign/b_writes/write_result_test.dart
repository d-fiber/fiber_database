// Copyright (C) 2026 Fiber
//
// All rights reserved. This script, including its code and logic, is the
// exclusive property of Fiber. Redistribution, reproduction,
// or modification of any part of this script is strictly prohibited
// without prior written permission from Fiber.
//
// Conditions of use:
// - The code may not be copied, duplicated, or used, in whole or in part,
//   for any purpose without explicit authorization.
// - Redistribution of this code, with or without modification, is not
//   permitted unless expressly agreed upon by Fiber.
// - The name "Fiber" and any associated branding, logos, or
//   trademarks may not be used to endorse or promote derived products
//   or services without prior written approval.
//
// Disclaimer:
// THIS SCRIPT AND ITS CODE ARE PROVIDED "AS IS" WITHOUT WARRANTY OF ANY KIND,
// EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE, OR NON-INFRINGEMENT. IN NO EVENT SHALL
// Fiber BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING BUT NOT LIMITED TO LOSS OF USE,
// DATA, PROFITS, OR BUSINESS INTERRUPTION) ARISING OUT OF OR RELATED TO THE USE
// OR INABILITY TO USE THIS SCRIPT, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// Unauthorized copying or reproduction of this script, in whole or in part,
// is a violation of applicable intellectual property laws and will result
// in legal action.

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import 'ledger_bed.dart';
import 'tables/ledger/account.dart';
import 'tables/ledger/database.tables.g.dart';

void main() {
  late LeaseTracker leases;
  late LedgerTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await openLedger(leases);
  });

  tearDown(() => leases.releaseAll());

  test('a switch on Written and Rejected reads the value, the conflict and '
      'the violation', () {
    // Arrange
    accountOf(db: db, handle: 'ann');

    String describe(WriteResult<Account> result) => switch (result) {
      Written(:final value) => 'written ${value.handle}',
      Rejected(conflict: WriteConflict.invalid, :final violation?) => 'invalid $violation',
      Rejected(:final conflict, :final table) => '${conflict.name} on $table',
    };

    // Act
    final written = describe(db.accounts.insert(const AccountDraft(handle: 'bob')));
    final unique = describe(db.accounts.insert(const AccountDraft(handle: 'ann')));
    final invalid = describe(db.accounts.insert(const AccountDraft(handle: 'tooooooolong')));

    // Assert
    expect(written, 'written bob');
    expect(unique, 'unique on ledger_accounts');
    expect(invalid, 'invalid handle must be from 1 to 8 characters');
  });

  test('map keeps a rejection with its conflict, valueOrNull and isWritten '
      'tell the two apart', () {
    // Arrange
    accountOf(db: db, handle: 'ann');

    // Act
    final written = db.accounts.insert(const AccountDraft(handle: 'bob')).map((account) => account.handle.length);
    final rejected = db.accounts.insert(const AccountDraft(handle: 'ann')).map((account) => account.handle.length);

    // Assert
    expect(written.valueOrNull, 3);
    expect(written.isWritten, isTrue);
    expect(rejected.valueOrNull, isNull);
    expect(rejected.isWritten, isFalse);
    expect((rejected as Rejected<int>).conflict, WriteConflict.unique);
  });

  test('orThrow throws an error that names the table, the conflict and the '
      'rule', () {
    // Act
    final result = db.accounts.insert(const AccountDraft(handle: 'a', credits: 20));

    // Assert
    expect(
      result.orThrow,
      throwsA(
        isA<DatabaseWriteRejectedError>()
            .having((error) => error.table, 'table', 'ledger_accounts')
            .having((error) => error.conflict, 'conflict', WriteConflict.invalid)
            .having((error) => error.message, 'message', contains('credits must be a number from 0 to 10')),
      ),
    );
  });

  test('a unique conflict says the table, not the column that holds the '
      'value', () {
    // Arrange
    accountOf(db: db, handle: 'ann');

    // Act
    final result = db.accounts.insert(const AccountDraft(handle: 'ann'));

    // Assert
    final rejected = result as Rejected<Account>;
    expect(rejected.conflict, WriteConflict.unique);
    expect(rejected.violation, isNull);
    expect(rejected.table, 'ledger_accounts');
  });

  test('an addition past the largest int is rejected as another rule, by '
      'updateByKey and by mergeBy', () {
    // Arrange
    final ping = db.pings.insert(const PingDraft(token: 't')).orThrow();
    db.pings.updateByKey(key: ping.id, values: (o) => o.hits(9223372036854775807)).orThrow();

    // Act
    final byKey = db.pings.updateByKey(key: ping.id, values: (o) => o.incrementHits(1));
    final merged = db.pings.mergeBy(
      draft: const PingDraft(token: 't'),
      onConflict: (o) => [o.token],
      onUpdate: (o) => o.incrementHits(1),
    );

    // Assert
    expect((byKey as Rejected).conflict, WriteConflict.other);
    expect((merged as Rejected).conflict, WriteConflict.other);
    expect(db.pings.find(ping.id)!.hits, 9223372036854775807);
  });

  test('an addition to the smallest int going below is rejected too', () {
    // Arrange
    final ping = db.pings.insert(const PingDraft(token: 't', hits: -9223372036854775808)).orThrow();

    // Act
    final result = db.pings.updateByKey(key: ping.id, values: (o) => o.incrementHits(-1));

    // Assert
    expect((result as Rejected).conflict, WriteConflict.other);
  });

  test('a rejection by a rule found after the write, on an addition, '
      'leaves the streams quiet', () async {
    // Arrange
    final ann = accountOf(db: db, handle: 'ann', credits: 10);
    var reads = 0;
    final subscription = db.accounts.all.stream().listen((_) => reads++);
    await pumpEventQueue();

    // Act
    final result = db.accounts.updateByKey(key: ann.id, values: (o) => o.incrementCredits(1));
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect((result as Rejected).conflict, WriteConflict.invalid);
    expect(reads, 1);
  });
}
