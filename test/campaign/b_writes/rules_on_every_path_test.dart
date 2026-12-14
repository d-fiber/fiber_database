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
import 'tables/ledger/slot.dart';

void main() {
  late LeaseTracker leases;
  late LedgerTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await openLedger(leases);
  });

  tearDown(() => leases.releaseAll());

  void expectInvalid(WriteResult<Object?> result, String field) {
    expect(result, isA<Rejected<Object?>>());
    final rejected = result as Rejected<Object?>;
    expect(rejected.conflict, WriteConflict.invalid);
    expect(rejected.violation?.field.value, field);
  }

  group('a value out of range is refused by every write', () {
    test('insert, insertAll, update, upsert and upsertAll', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann');

      // Act
      final inserted = db.accounts.insert(const AccountDraft(handle: 'bob', credits: 11));
      final insertedAll = db.accounts.insertAll(const [
        AccountDraft(handle: 'cid'),
        AccountDraft(handle: 'dan', credits: -1),
      ]);
      final updated = db.accounts.update(stored.copyWith(credits: 99));
      final upserted = db.accounts.upsert(stored.copyWith(credits: 11));
      final upsertedAll = db.accounts.upsertAll([stored.copyWith(credits: 11)]);

      // Assert
      expectInvalid(inserted, 'credits');
      expectInvalid(insertedAll, 'credits');
      expectInvalid(updated, 'credits');
      expectInvalid(upserted, 'credits');
      expectInvalid(upsertedAll, 'credits');
      expect(db.accounts.all.count(), 1);
      expect(db.accounts.find(stored.id)!.credits, 0);
    });

    test('a value set by updateByKey, a query update, upsertBy and '
        'mergeBy', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann');

      // Act
      final byKey = db.accounts.updateByKey(key: stored.id, values: (o) => o.credits(11));
      final byQuery = db.accounts.where((o) => o.id.eq(stored.id)).update((o) => o.credits(11));
      final upsertedBy = db.accounts.upsertBy(
        draft: const AccountDraft(handle: 'ann', credits: 11),
        onConflict: (o) => [o.handle],
      );
      final upsertedByUpdate = db.accounts.upsertBy(
        draft: const AccountDraft(handle: 'ann'),
        onConflict: (o) => [o.handle],
        onUpdate: (o) => o.credits(11),
      );
      final merged = db.accounts.mergeBy(
        draft: const AccountDraft(handle: 'ann'),
        onConflict: (o) => [o.handle],
        onUpdate: (o) => o.credits(-3),
      );

      // Assert
      expectInvalid(byKey, 'credits');
      expectInvalid(byQuery, 'credits');
      expectInvalid(upsertedBy, 'credits');
      expectInvalid(upsertedByUpdate, 'credits');
      expectInvalid(merged, 'credits');
      expect(db.accounts.find(stored.id)!.credits, 0);
    });

    test('a value set then added to is checked as the sum', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann');

      // Act
      final result = db.accounts.updateByKey(key: stored.id, values: (o) => o.credits(9)..incrementCredits(2));

      // Assert
      expectInvalid(result, 'credits');
      expect(db.accounts.find(stored.id)!.credits, 0);
    });
  });

  group('an addition that would leave the range is refused', () {
    test('by updateByKey, and the row keeps its value', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann', credits: 9);

      // Act
      final result = db.accounts.updateByKey(key: stored.id, values: (o) => o.incrementCredits(5));

      // Assert
      expectInvalid(result, 'credits');
      expect(db.accounts.find(stored.id)!.credits, 9);
    });

    test('by a query update, which keeps every row when one would break '
        'the rule', () {
      // Arrange
      final low = accountOf(db: db, handle: 'low', credits: 1);
      final high = accountOf(db: db, handle: 'high', credits: 8);

      // Act
      final result = db.accounts.where((o) => o.credits.gte(0)).update((o) => o.incrementCredits(3));

      // Assert
      expectInvalid(result, 'credits');
      expect(db.accounts.find(low.id)!.credits, 1);
      expect(db.accounts.find(high.id)!.credits, 8);
    });

    test('by a query update that stays in range, which writes', () {
      // Arrange
      final low = accountOf(db: db, handle: 'low', credits: 1);

      // Act
      final result = db.accounts.where((o) => o.id.eq(low.id)).update((o) => o.incrementCredits(-1));

      // Assert
      expect(result.orThrow(), 1);
      expect(db.accounts.find(low.id)!.credits, 0);
    });

    test('by upsertBy and mergeBy on a conflict', () {
      // Arrange
      db.slots.insert(Slot(device: 'a', slot: 1, level: 99, updatedAt: DateTime.utc(2000)));
      final key = Slot(device: 'a', slot: 1, updatedAt: DateTime.utc(2000));

      // Act
      final merged = db.slots.mergeBy(
        draft: key,
        onConflict: (o) => [o.device, o.slot],
        onUpdate: (o) => o.incrementLevel(2),
      );
      final upserted = db.slots.upsertBy(
        draft: key,
        onConflict: (o) => [o.device, o.slot],
        onUpdate: (o) => o.incrementLevel(2),
      );

      // Assert
      expectInvalid(merged, 'level');
      expectInvalid(upserted, 'level');
      expect(db.slots.find(const SlotKey(device: 'a', slot: 1))!.level, 99);
    });

    test('an addition in range on a conflict writes and keeps counting', () {
      // Arrange
      final key = Slot(device: 'a', slot: 1, updatedAt: DateTime.utc(2000));

      // Act
      for (var index = 0; index < 3; index++) {
        db.slots
            .mergeBy(draft: key, onConflict: (o) => [o.device, o.slot], onUpdate: (o) => o.incrementLevel(10))
            .orThrow();
      }

      // Assert
      expect(db.slots.find(const SlotKey(device: 'a', slot: 1))!.level, 20);
    });
  });

  group('the length of a text counts its characters', () {
    test('an emoji outside the basic plane counts once, a combining accent '
        'counts apart', () {
      // Act
      final emoji = db.accounts.insert(const AccountDraft(handle: '😀😀😀😀😀😀😀😀'));
      final tooLong = db.accounts.insert(const AccountDraft(handle: '😀😀😀😀😀😀😀😀😀'));
      final combined = db.accounts.insert(const AccountDraft(handle: 'éééée'));

      // Assert
      expect(emoji, isA<Written<Account>>());
      expectInvalid(tooLong, 'handle');
      expectInvalid(combined, 'handle');
    });

    test('an empty text breaks a minimum of 1', () {
      // Act
      final result = db.accounts.insert(const AccountDraft(handle: ''));

      // Assert
      expectInvalid(result, 'handle');
    });
  });

  group('a pattern matches the whole text', () {
    test('two letters match, one or three do not', () {
      // Act
      final two = db.accounts.insert(const AccountDraft(handle: 'a', code: 'FR'));
      final one = db.accounts.insert(const AccountDraft(handle: 'b', code: 'F'));
      final three = db.accounts.insert(const AccountDraft(handle: 'c', code: 'FRA'));

      // Assert
      expect(two, isA<Written<Account>>());
      expectInvalid(one, 'code');
      expectInvalid(three, 'code');
    });

    test('a character outside the basic plane is one character for a '
        'pattern, as for a length', () {
      // Act
      final one = db.accounts.insert(const AccountDraft(handle: 'a', code: '😀'));
      final two = db.accounts.insert(const AccountDraft(handle: 'b', code: '😀👍'));
      final accented = db.accounts.insert(const AccountDraft(handle: 'c', code: 'éè'));

      // Assert
      expect(one, isA<Rejected<Account>>());
      expect(two, isA<Written<Account>>());
      expect(accented, isA<Written<Account>>());
    });

    test('a dot does not match a line break', () {
      // Act
      final result = db.accounts.insert(const AccountDraft(handle: 'a', code: 'F\n'));

      // Assert
      expectInvalid(result, 'code');
    });
  });

  group('a rejected write runs no statement', () {
    test('the version, the times and the counters of the table stay', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann');

      // Act
      db.accounts.update(stored.copyWith(credits: 50));
      db.accounts.updateByKey(key: stored.id, values: (o) => o.credits(50));
      final next = accountOf(db: db, handle: 'bob');

      // Assert
      final read = db.accounts.find(stored.id)!;
      expect(read.version, 1);
      expect(read.updatedAt, stored.updatedAt);
      expect(next.id, stored.id + 1);
    });
  });

  group('an import is checked against the rules, as an insert is', () {
    test('a row that breaks a rule is refused with its index and field, and '
        'nothing is kept', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann');
      db.database.execute('UPDATE ledger_accounts SET credits = 50 WHERE id = ?', [stored.id]);
      final backup = db.exportJson();
      db.accounts.where((o) => o.id.eq(stored.id)).update((o) => o.credits(1));

      // Act
      final result = db.importJson(backup);

      // Assert
      expect(result, isA<TransferRejected>());
      final rejected = result as TransferRejected;
      expect(rejected.problem, TransferProblem.invalid);
      expect(rejected.table, 'ledger_accounts');
      expect(rejected.row, 0);
      expect(rejected.violation?.field, const FieldName('credits'));
      expect(rejected.detail, contains('row 0 of ledger_accounts'));
      expect(db.accounts.find(stored.id)!.credits, 1);
    });

    test('the import of one table checks its rules too', () {
      // Arrange
      final stored = accountOf(db: db, handle: 'ann');
      db.database.execute('UPDATE ledger_accounts SET credits = 50 WHERE id = ?', [stored.id]);
      final backup = db.accounts.exportJson();

      // Act
      final result = db.accounts.importJson(backup);

      // Assert
      expect(result, isA<TransferRejected>());
      expect((result as TransferRejected).problem, TransferProblem.invalid);
    });
  });
}
