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

import 'dart:async';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_bed.dart';
import 'ledger_bed.dart';
import 'tables/ledger/database.tables.g.dart';

void main() {
  late LeaseTracker leases;
  late LedgerTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeLedger(leases);
  });

  tearDown(() => leases.release());

  List<String> handles() => db.accounts.order(column: (o) => o.id).get().map((account) => account.handle).toList();

  group('nesting', () {
    test('a middle transaction that throws, caught by the outer one, undoes '
        'itself and the innermost, and the outer one commits', () {
      // Act
      db.transaction(() {
        accountOf(db: db, handle: 'outer');
        try {
          db.transaction(() {
            accountOf(db: db, handle: 'middle');
            db.transaction(() => accountOf(db: db, handle: 'inner'));
            throw const _Undo('middle');
          });
        } on _Undo {
          accountOf(db: db, handle: 'after');
        }
      });

      // Assert
      expect(handles(), ['outer', 'after']);
    });

    test('a hundred nested savepoints commit together', () {
      // Arrange
      void nest(int depth) {
        if (depth == 100) return;
        db.transaction(() {
          accountOf(db: db, handle: 'd$depth');
          nest(depth + 1);
        });
      }

      // Act
      nest(0);

      // Assert
      expect(db.accounts.all.count(), 100);
    });

    test('a transaction answers the value of its action, a nested one too', () {
      // Act
      final value = db.transaction(() => db.transaction(() => 42));

      // Assert
      expect(value, 42);
    });

    test('a transaction opened by hand with BEGIN takes the typed '
        'transaction as a savepoint, and a ROLLBACK by hand undoes both', () {
      // Arrange
      db.database.execute('BEGIN');

      // Act
      db.transaction(() => accountOf(db: db, handle: 'inside'));
      db.database.execute('ROLLBACK');

      // Assert
      expect(db.accounts.all.count(), 0);
    });
  });

  group('an action that answers a Future', () {
    test('a nested one undoes only itself, and the outer one goes on', () {
      // Act
      db.transaction(() {
        accountOf(db: db, handle: 'outer');
        expect(
          () => db.transaction(() async => accountOf(db: db, handle: 'async')),
          throwsA(isA<DatabaseAsyncTransactionError>()),
        );
      });

      // Assert
      expect(handles(), ['outer']);
    });

    test('a write after its await runs later, outside any transaction, and '
        'is kept', () async {
      // Arrange
      final done = Completer<void>();

      // Act
      expect(
        () => db.transaction(() async {
          accountOf(db: db, handle: 'before');
          await Future<void>.delayed(Duration.zero);
          accountOf(db: db, handle: 'after');
          done.complete();
        }),
        throwsA(isA<DatabaseAsyncTransactionError>()),
      );
      await done.future;

      // Assert
      expect(handles(), ['after']);
    });
  });

  group('modules', () {
    test('a transaction undoes the writes of another module made inside it', () async {
      // Arrange
      final library = await initializeLibrary(leases: leases);

      // Act
      expect(
        () => db.transaction(() {
          accountOf(db: db, handle: 'ann');
          library.tags.insert(const TagDraft('novel')).orThrow();
          throw const _Undo('undo');
        }),
        throwsA(isA<_Undo>()),
      );

      // Assert
      expect(db.accounts.all.count(), 0);
      expect(library.tags.all.count(), 0);
    });

    test('a transaction of one module nests in the transaction of another', () async {
      // Arrange
      final library = await initializeLibrary(leases: leases);

      // Act
      library.transaction(() {
        library.tags.insert(const TagDraft('novel')).orThrow();
        try {
          db.transaction(() {
            accountOf(db: db, handle: 'ann');
            throw const _Undo('inner');
          });
        } on _Undo {
          return;
        }
      });

      // Assert
      expect(library.tags.all.count(), 1);
      expect(db.accounts.all.count(), 0);
    });
  });

  group('after dispose', () {
    test('every write and transaction throws the typed error', () async {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      await db.dispose();

      // Act and assert
      expect(() => db.accounts.insert(const AccountDraft(handle: 'b')), throwsA(isA<NotInitializedError>()));
      expect(() => db.accounts.update(ann), throwsA(isA<NotInitializedError>()));
      expect(() => db.accounts.keys([ann.id]).delete(), throwsA(isA<NotInitializedError>()));
      expect(() => db.transaction(() => 1), throwsA(isA<NotInitializedError>()));
    });
  });

  group('streams', () {
    test('a listener that writes to the table it follows gets the rows '
        'again, once per write', () async {
      // Arrange
      final seen = <int>[];
      final subscription = db.accounts.all.stream().listen((rows) {
        seen.add(rows.length);
        if (rows.length == 1) accountOf(db: db, handle: 'echo');
      });
      await pumpEventQueue();

      // Act
      accountOf(db: db, handle: 'ann');
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, [0, 1, 2]);
    });

    test('a listener that opens a transaction while another one is open '
        'is never called inside it', () async {
      // Arrange
      var isSameInside = false;
      var isCalledInside = false;
      final subscription = db.accounts.all.stream().listen((_) {
        isCalledInside = isCalledInside || isSameInside;
        db.transaction(() => db.accounts.all.count());
      });
      await pumpEventQueue();

      // Act
      db.transaction(() {
        isSameInside = true;
        accountOf(db: db, handle: 'ann');
        isSameInside = false;
      });
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(isCalledInside, isFalse);
    });
  });

  group('rollback', () {
    test('a rollback undoes the search index, the lists, the soft deletes '
        'and gives back the numbers of the rolled back rows', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final topic = topicOf(db: db, name: 't');
      final post = postOf(db: db, author: ann, body: 'zebra', topics: [topic]);

      // Act
      expect(
        () => db.transaction(() {
          db.posts.key(post.id).delete().orThrow();
          postOf(db: db, author: ann, body: 'yak', topics: [topic, topic]);
          db.accounts.key(ann.id).delete().orThrow();
          accountOf(db: db, handle: 'tmp');
          throw const _Undo('undo');
        }),
        throwsA(isA<_Undo>()),
      );
      final next = accountOf(db: db, handle: 'next');

      // Assert
      expect(db.posts.search('zebra').get().single.id, post.id);
      expect(db.posts.search('yak').get(), isEmpty);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 1);
      expect(db.accounts.key(ann.id).get(), isNotNull);
      expect(next.id, ann.id + 1);
    });

    test('fifty thousand inserts in one transaction, rolled back, leave '
        'nothing', () {
      // Act
      expect(
        () => db.transaction(() {
          for (var index = 0; index < 50000; index++) {
            db.accounts.insert(AccountDraft(handle: 'a$index')).orThrow();
          }
          throw const _Undo('undo');
        }),
        throwsA(isA<_Undo>()),
      );

      // Assert
      expect(rowsIn(db: db, table: 'ledger_accounts'), 0);
    });

    test('fifty thousand inserts in one transaction commit', () {
      // Act
      db.transaction(() {
        for (var index = 0; index < 50000; index++) {
          db.accounts.insert(AccountDraft(handle: 'a$index')).orThrow();
        }
      });

      // Assert
      expect(db.accounts.all.count(), 50000);
    });
  });
}

/// The exception a test throws to undo a transaction.
final class _Undo implements Exception {
  final String reason;

  const _Undo(this.reason);
}
