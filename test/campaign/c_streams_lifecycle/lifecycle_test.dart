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
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/test_module.dart';

TestModule _module({required String name, List<String> tables = const ['rows']}) => TestModule(
  name: name,
  migrations: [
    DatabaseMigration.sql(tables.map((table) => 'CREATE TABLE ${name}_$table (id INTEGER) STRICT').toList()),
  ],
);

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.release());

  group('initialize', () {
    test('twice in a row opens once and keeps the first database', () async {
      // Arrange
      final first = sqlite3.openInMemory();
      final second = sqlite3.openInMemory();
      addTearDown(second.close);

      // Act
      await Database.initialize(database: first);
      await Database.initialize(database: second);
      final lease = await leases.open(module: _module(name: 'cart'));

      // Assert
      expect(lease.database, same(first));
    });

    test('a hundred calls at once share one opening', () async {
      // Arrange
      final database = sqlite3.openInMemory();
      final changes = <bool>[];
      final subscription = Database.isInitialized.stream.listen(changes.add);
      await pumpEventQueue();

      // Act
      await Future.wait([for (var index = 0; index < 100; index++) Database.initialize(database: database)]);
      await leases.open(module: _module(name: 'cart'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(changes, [false, true]);
    });

    test('alone keeps the database open until a first lease is released', () async {
      // Arrange
      await Database.initialize(database: sqlite3.openInMemory());

      // Act
      final lease = Database.lease(_module(name: 'cart'));
      final isOpenWithLease = Database.isInitialized.value;
      lease.release();

      // Assert
      expect(isOpenWithLease, isTrue);
      expect(Database.isInitialized.value, isFalse);
    });
  });

  group('isInitialized', () {
    test('tells every opening and closing, in order', () async {
      // Arrange
      final changes = <bool>[];
      final subscription = Database.isInitialized.stream.listen(changes.add);
      await pumpEventQueue();

      // Act
      for (var round = 0; round < 3; round++) {
        final lease = await Database.open(
          module: _module(name: 'cart'),
          database: sqlite3.openInMemory(),
        );
        await pumpEventQueue();
        lease.release();
        await pumpEventQueue();
      }
      await subscription.cancel();

      // Assert
      expect(changes, [false, true, false, true, false, true, false]);
    });

    test('is already false when the last release returns, and true when '
        'open returns', () async {
      // Arrange
      final lease = await Database.open(
        module: _module(name: 'cart'),
        database: sqlite3.openInMemory(),
      );
      final isInitializedAfterOpen = Database.isInitialized.value;

      // Act
      lease.release();

      // Assert
      expect(isInitializedAfterOpen, isTrue);
      expect(Database.isInitialized.value, isFalse);
    });
  });

  group('open, close and open again', () {
    test('twenty rounds on a file keep its rows', () async {
      // Arrange
      final folder = DatabaseFolder();
      addTearDown(folder.delete);

      // Act
      for (var round = 0; round < 20; round++) {
        final lease = await Database.open(
          module: _module(name: 'cart'),
          database: await folder.open(),
        );
        lease.database.execute('INSERT INTO cart_rows VALUES (?)', [round]);
        lease.release();
      }
      final lease = await leases.open(
        module: _module(name: 'cart'),
        database: await folder.open(),
      );

      // Assert
      expect(countRows(database: lease.database, table: 'cart_rows'), 20);
    });

    test('typed tables disposed and set up again on the same file read their '
        'rows, and the old ones keep refusing', () async {
      // Arrange
      final folder = DatabaseFolder();
      addTearDown(folder.delete);
      final first = NotesTables();
      await first.initialize(database: await folder.open());
      first.notes.insert(const NoteDraft(text: 'kept'));
      await first.dispose();

      // Act
      final second = NotesTables();
      await second.initialize(database: await folder.open());
      leases.track(second.lease);

      // Assert
      expect(second.notes.all.get().single.text, 'kept');
      expect(() => first.notes.all.get(), throwsA(isA<NotInitializedError>()));
    });
  });

  group('a released lease', () {
    test('released twice, then once more by another, counts each lease once', () async {
      // Arrange
      final first = await Database.open(
        module: _module(name: 'cart'),
        database: sqlite3.openInMemory(),
      );
      final second = await leases.open(module: _module(name: 'shop'));

      // Act
      first
        ..release()
        ..release()
        ..release();

      // Assert
      expect(Database.leaseCount, 1);
      expect(second.isReleased, isFalse);
      expect(Database.isInitialized.value, isTrue);
    });

    test('refuses every use of its typed tables with the typed error', () async {
      // Arrange
      await leases.open(
        module: _module(name: 'keep'),
        database: sqlite3.openInMemory(),
      );
      final notes = NotesTables();
      await notes.initialize();
      final note = notes.notes.insert(const NoteDraft(text: 'a')).orThrow();
      await notes.dispose();
      final uses = <String, Object? Function()>{
        'database': () => notes.database,
        'get': () => notes.notes.all.get(),
        'first': () => notes.notes.all.first(),
        'count': () => notes.notes.all.count(),
        'exists': () => notes.notes.all.exists(),
        'find': () => notes.notes.key(note.id).get(),
        'insert': () => notes.notes.insert(const NoteDraft(text: 'b')),
        'insertAll': () => notes.notes.all.insert([const NoteDraft(text: 'b')]),
        'update': () => notes.notes.update(note),
        'delete': () => notes.notes.key(note.id).delete(),
        'where delete': () => notes.notes.where((o) => o.text.eq('a')).delete(),
        'where update': () => notes.notes.where((o) => o.text.eq('a')).update((u) => u.text('c')),
        'select': () => notes.notes.all.select((o) => o.text).get(),
        'group': () => notes.notes.groupBy((o) => o.text).count().get(),
        'sum': () => notes.notes.all.count(),
        'join': () =>
            notes.notes.join(other: notes.folders, on: (first, second) => first.folderId.eqColumn(second.id)).get(),
        'transaction': () => notes.transaction(() => 1),
        'export': notes.exportJson,
      };
      final refused = <String>[];

      // Act
      for (final MapEntry(:key, :value) in uses.entries) {
        try {
          value();
        } on Object catch (error) {
          if (error is NotInitializedError) refused.add(key);
        }
      }

      // Assert
      expect(refused, uses.keys.toList());
    });

    test('disposing typed tables twice does nothing more', () async {
      // Arrange
      final notes = NotesTables();
      await notes.initialize(database: sqlite3.openInMemory());

      // Act
      await notes.dispose();
      await notes.dispose();

      // Assert
      expect(Database.leaseCount, 0);
      expect(Database.isInitialized.value, isFalse);
    });
  });

  group('many leases', () {
    test('a thousand leases of twenty modules close the file with the last '
        'only', () async {
      // Arrange
      final modules = [for (var index = 0; index < 20; index++) _module(name: 'm$index')];
      final database = sqlite3.openInMemory();
      final taken = await Future.wait([
        for (var index = 0; index < 1000; index++) Database.open(module: modules[index % 20], database: database),
      ]);
      final openUntilLast = <bool>[];

      // Act
      for (final lease in taken) {
        openUntilLast.add(Database.isInitialized.value);
        lease.release();
      }

      // Assert
      expect(openUntilLast.every((open) => open), isTrue);
      expect(Database.isInitialized.value, isFalse);
      expect(() => database.select('SELECT 1'), throwsA(anything));
    });
  });

  group('modules', () {
    test('a name SQLite keeps for itself is refused', () {
      // Arrange
      const names = ['sqlite', 'sqlite_stat', 'sqlite_x1'];

      // Act
      final refused = [
        for (final name in names)
          if (_refused(name)) name,
      ];

      // Assert
      expect(refused, names);
      expect(_refused('sqlitex'), isFalse);
    });

    test('every name that cannot prefix a table is refused', () {
      // Arrange
      const names = ['', '1a', '_a', 'A', 'aB', 'a-b', 'a b', 'a.b', 'é', 'a;DROP', 'app_database', '"a"'];

      // Act
      final refused = [
        for (final name in names)
          if (_refused(name)) name,
      ];

      // Assert
      expect(refused, names);
    });

    test('the names close to the reserved one are accepted', () {
      // Arrange
      const names = ['app', 'app_databases', 'app_database_2', 'a', 'a__b'];

      // Act
      final accepted = [
        for (final name in names)
          if (!_refused(name)) name,
      ];

      // Assert
      expect(accepted, names);
    });

    test('a module whose prefix reaches the table of the versions is '
        'refused before its migration and keeps the versions', () async {
      // Arrange
      await leases.open(
        module: _module(name: 'cart'),
        database: sqlite3.openInMemory(),
      );
      final app = _module(name: 'app', tables: ['database_modules']);

      // Act
      void lease() => Database.lease(app);

      // Assert
      expect(lease, throwsA(isA<DatabaseOverlappingModuleError>()));
      expect(Database.versionOf(ModuleName('cart')), 1);
    });

    test('two modules whose prefixes overlap are refused at the first '
        'migration of the second one', () async {
      // Arrange
      await leases.open(
        module: _module(name: 'a', tables: ['b_c']),
        database: sqlite3.openInMemory(),
      );
      final other = _module(name: 'a_b', tables: ['c']);

      // Act
      void lease() => Database.lease(other);

      // Assert
      expect(lease, throwsA(isA<DatabaseOverlappingModuleError>().having((error) => error.other, 'other', 'a')));
      expect(Database.versionOf(ModuleName('a_b')), 0);
    });

    test('two modules of the same name share one version: the one with '
        'fewer steps is refused as a downgrade', () async {
      // Arrange
      await leases.open(
        module: TestModule(
          name: 'twin',
          migrations: const [
            DatabaseMigration.sql(['CREATE TABLE twin_a (id INTEGER)']),
            DatabaseMigration.sql(['CREATE TABLE twin_b (id INTEGER)']),
          ],
        ),
        database: sqlite3.openInMemory(),
      );
      final shorter = _module(name: 'twin');

      // Act
      void lease() => Database.lease(shorter);

      // Assert
      expect(lease, throwsA(isA<DatabaseDowngradeError>()));
    });

    test('two modules of the same name share one version: the one with more '
        'steps runs only those past the shared version', () async {
      // Arrange
      await leases.open(
        module: _module(name: 'twin', tables: ['a']),
        database: sqlite3.openInMemory(),
      );
      final first = CountedMigration('CREATE TABLE twin_first (id INTEGER)');
      final second = CountedMigration('CREATE TABLE twin_second (id INTEGER)');
      final longer = TestModule(name: 'twin', migrations: [first.step, second.step]);

      // Act
      leases.track(Database.lease(longer));

      // Assert
      expect([first.runs, second.runs], [0, 1]);
      expect(Database.versionOf(ModuleName('twin')), 2);
    });

    test('a module with no migration takes a lease and keeps no version', () async {
      // Arrange
      final empty = TestModule(name: 'empty', migrations: const []);

      // Act
      await leases.open(module: empty, database: sqlite3.openInMemory());

      // Assert
      expect(Database.versionOf(ModuleName('empty')), 0);
    });
  });

  group('a database closed under a listener', () {
    test('a listener of isInitialized that opens again when it closes gets '
        'a working database', () async {
      // Arrange
      final reopened = Completer<DatabaseLease>();
      final subscription = Database.isInitialized.stream.listen((open) async {
        if (open || reopened.isCompleted) return;
        reopened.complete(
          await Database.open(
            module: _module(name: 'cart'),
            database: sqlite3.openInMemory(),
          ),
        );
      });
      final lease = await Database.open(
        module: _module(name: 'cart'),
        database: sqlite3.openInMemory(),
      );
      await pumpEventQueue();

      // Act
      lease.release();
      final again = leases.track(await reopened.future.timeout(const Duration(seconds: 1)));
      await subscription.cancel();

      // Assert
      expect(again.database.select('SELECT count(*) FROM cart_rows'), hasLength(1));
    });
  });
}

bool _refused(String name) {
  try {
    ModuleName(name);
    return false;
  } on Object catch (error) {
    return error is DatabaseInvalidModuleNameError;
  }
}
