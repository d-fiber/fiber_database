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
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../support/test_module.dart';

void main() {
  final leases = <DatabaseLease>[];

  Future<void> initialize() => Database.initialize(database: sqlite3.openInMemory());

  DatabaseLease lease(DatabaseModule module) {
    final taken = Database.lease(module);
    leases.add(taken);
    return taken;
  }

  bool hasTable({required CommonDatabase database, required String name}) =>
      database.select("SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?", [name]).isNotEmpty;

  tearDown(() {
    for (final taken in leases) {
      taken.release();
    }
    leases.clear();
  });

  group('initialize', () {
    test('two calls at once share one opening', () async {
      // Arrange
      final first = initialize();

      // Act
      final second = initialize();

      // Assert
      expect(second, same(first));
      await first;
      lease(TestModule(name: 'notes', migrations: const []));
    });

    test('a call while open keeps the database already open', () async {
      // Arrange
      await initialize();
      final kept = lease(TestModule(name: 'notes', migrations: const [])).database;
      final other = sqlite3.openInMemory();
      addTearDown(other.close);

      // Act
      await Database.initialize(database: other);

      // Assert
      expect(lease(TestModule(name: 'cart', migrations: const [])).database, same(kept));
    });

    test('a failed opening can be tried again', () async {
      // Arrange
      final closed = sqlite3.openInMemory()..close();
      await expectLater(Database.initialize(database: closed), throwsA(anything));

      // Act
      await initialize();

      // Assert
      expect(Database.isInitialized.value, isTrue);
      lease(TestModule(name: 'notes', migrations: const []));
    });

    test('a lease before initialize is a setup error', () {
      // Arrange
      final module = TestModule(name: 'notes', migrations: const []);

      // Act
      void take() => Database.lease(module);

      // Assert
      expect(take, throwsA(isA<NotInitializedError>()));
    });
  });

  group('isInitialized', () {
    test('is false before the database opens', () {
      // Arrange
      final isInitialized = Database.isInitialized;

      // Act
      final isReady = isInitialized.value;

      // Assert
      expect(isReady, isFalse);
    });

    test('is true once open completes and false once the last lease is '
        'released', () async {
      // Arrange
      final seen = <bool>[];
      final subscription = Database.isInitialized.stream.listen(seen.add);
      final taken = await Database.open(
        module: TestModule(name: 'notes', migrations: const []),
        database: sqlite3.openInMemory(),
      );
      final isInitializedWhileOpen = Database.isInitialized.value;

      // Act
      taken.release();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(isInitializedWhileOpen, isTrue);
      expect(Database.isInitialized.value, isFalse);
      expect(seen, [false, true, false]);
    });

    test('is true once initialize alone completes', () async {
      // Arrange
      final opening = initialize();

      // Act
      await opening;

      // Assert
      expect(Database.isInitialized.value, isTrue);
      lease(TestModule(name: 'notes', migrations: const []));
    });

    test('stays false when the opening fails', () async {
      // Arrange
      final seen = <bool>[];
      final subscription = Database.isInitialized.stream.listen(seen.add);
      final closed = sqlite3.openInMemory()..close();

      // Act
      await expectLater(Database.initialize(database: closed), throwsA(anything));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(Database.isInitialized.value, isFalse);
      expect(seen, [false]);
    });
  });

  group('modules', () {
    test('a lease runs the migrations and keeps the version', () async {
      // Arrange
      await initialize();
      final module = TestModule(
        name: 'cart',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER NOT NULL PRIMARY KEY) STRICT']),
          DatabaseMigration.sql(['ALTER TABLE cart_items ADD COLUMN name TEXT']),
        ],
      );

      // Act
      final taken = lease(module);

      // Assert
      expect(Database.versionOf(module.name), 2);
      expect(hasTable(database: taken.database, name: 'cart_items'), isTrue);
    });

    test('only the missing migrations run', () async {
      // Arrange
      await initialize();
      final first = CountedMigration('CREATE TABLE cart_items (id INTEGER NOT NULL PRIMARY KEY) STRICT');
      final second = CountedMigration('ALTER TABLE cart_items ADD COLUMN name TEXT');
      lease(TestModule(name: 'cart', migrations: [first.step]));

      // Act
      lease(TestModule(name: 'cart', migrations: [first.step, second.step]));
      lease(TestModule(name: 'cart', migrations: [first.step, second.step]));

      // Assert
      expect(first.runs, 1);
      expect(second.runs, 1);
      expect(Database.versionOf(ModuleName('cart')), 2);
    });

    test('two modules keep their own versions side by side', () async {
      // Arrange
      await initialize();
      final cart = TestModule(
        name: 'cart',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER) STRICT']),
        ],
      );
      final notes = TestModule(
        name: 'notes',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE notes_pages (id INTEGER) STRICT']),
          DatabaseMigration.sql(['CREATE TABLE notes_tags (id INTEGER) STRICT']),
        ],
      );

      // Act
      final database = lease(cart).database;
      lease(notes);

      // Assert
      expect(Database.versionOf(cart.name), 1);
      expect(Database.versionOf(notes.name), 2);
      expect(hasTable(database: database, name: 'cart_items'), isTrue);
      expect(hasTable(database: database, name: 'notes_tags'), isTrue);
    });

    test('a failed migration keeps none of the missing migrations', () async {
      // Arrange
      await initialize();
      final database = lease(TestModule(name: 'notes', migrations: const [])).database;
      final module = TestModule(
        name: 'cart',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER) STRICT']),
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER) STRICT']),
        ],
      );

      // Act
      void take() => lease(module);

      // Assert
      expect(
        take,
        throwsA(
          isA<DatabaseMigrationError>()
              .having((error) => error.version, 'version', 2)
              .having((error) => error.module, 'module', module.name),
        ),
      );
      expect(Database.versionOf(module.name), 0);
      expect(hasTable(database: database, name: 'cart_items'), isFalse);
      expect(database.autocommit, isTrue);
    });

    test('a database newer than the module is a setup error', () async {
      // Arrange
      await initialize();
      lease(
        TestModule(
          name: 'cart',
          migrations: const [
            DatabaseMigration.sql(['CREATE TABLE cart_a (id INTEGER) STRICT']),
            DatabaseMigration.sql(['CREATE TABLE cart_b (id INTEGER) STRICT']),
          ],
        ),
      );
      final older = TestModule(
        name: 'cart',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE cart_a (id INTEGER) STRICT']),
        ],
      );

      // Act
      void take() => lease(older);

      // Assert
      expect(take, throwsA(isA<DatabaseDowngradeError>()));
    });

    test('a module name refuses what would not prefix a table', () {
      // Arrange
      const values = ['', 'Cart', '1cart', 'cart-items', 'app_database'];

      // Act
      final names = values
          .map(
            (value) =>
                () => ModuleName(value),
          )
          .toList();

      // Assert
      for (final name in names) {
        expect(name, throwsA(isA<DatabaseInvalidModuleNameError>()));
      }
    });

    test('a module name prefixes its tables', () {
      // Arrange
      final name = ModuleName('logan');

      // Act
      final table = name.table('runs');

      // Assert
      expect(table, 'logan_runs');
    });
  });

  group('open', () {
    test('open initializes the database and takes a lease', () async {
      // Arrange
      final module = TestModule(
        name: 'cart',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER) STRICT']),
        ],
      );

      // Act
      final taken = await Database.open(module: module, database: sqlite3.openInMemory());
      leases.add(taken);

      // Assert
      expect(Database.isInitialized.value, isTrue);
      expect(Database.leaseCount, 1);
      expect(hasTable(database: taken.database, name: 'cart_items'), isTrue);
    });

    test('two modules opening at once share one database', () async {
      // Arrange
      final first = Database.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: sqlite3.openInMemory(),
      );

      // Act
      final second = Database.open(
        module: TestModule(name: 'notes', migrations: const []),
      );

      // Assert
      final cart = await first;
      final notes = await second;
      leases.addAll([cart, notes]);
      expect(notes.database, same(cart.database));
      expect(Database.leaseCount, 2);
    });

    test('a module releasing its last lease while another opens keeps the file', () async {
      // Arrange
      final cart = await Database.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: sqlite3.openInMemory(),
      );
      final database = cart.database;
      final opening = Database.open(
        module: TestModule(name: 'notes', migrations: const []),
      );

      // Act
      cart.release();
      final notes = await opening;
      leases.add(notes);

      // Assert
      expect(Database.isInitialized.value, isTrue);
      expect(Database.leaseCount, 1);
      expect(notes.database, same(database));
      expect(notes.database.select('SELECT 1'), hasLength(1));
    });

    test('the release after an opening closes the file', () async {
      // Arrange
      final cart = await Database.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: sqlite3.openInMemory(),
      );
      final opening = Database.open(
        module: TestModule(name: 'notes', migrations: const []),
      );
      cart.release();
      final notes = await opening;

      // Act
      notes.release();

      // Assert
      expect(Database.isInitialized.value, isFalse);
    });

    test('a failed migration in open closes the file it opened', () async {
      // Arrange
      final module = TestModule(
        name: 'cart',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER) STRICT']),
          DatabaseMigration.sql(['CREATE TABLE cart_items (id INTEGER) STRICT']),
        ],
      );

      // Act
      final opening = Database.open(module: module, database: sqlite3.openInMemory());

      // Assert
      await expectLater(opening, throwsA(isA<DatabaseMigrationError>()));
      expect(Database.isInitialized.value, isFalse);
    });

    test('a failed migration in open keeps the leases of others', () async {
      // Arrange
      final cart = await Database.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: sqlite3.openInMemory(),
      );
      leases.add(cart);
      final broken = TestModule(
        name: 'notes',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE notes_a (id INTEGER) STRICT']),
          DatabaseMigration.sql(['CREATE TABLE notes_a (id INTEGER) STRICT']),
        ],
      );

      // Act
      final opening = Database.open(module: broken);

      // Assert
      await expectLater(opening, throwsA(isA<DatabaseMigrationError>()));
      expect(Database.isInitialized.value, isTrue);
      expect(cart.database.select('SELECT 1'), hasLength(1));
    });

    test('open opens again after the last release', () async {
      // Arrange
      final cart = await Database.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: sqlite3.openInMemory(),
      );
      cart.release();

      // Act
      final again = await Database.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: sqlite3.openInMemory(),
      );
      leases.add(again);

      // Assert
      expect(Database.isInitialized.value, isTrue);
      expect(again.database.select('SELECT 1'), hasLength(1));
    });
  });

  group('leases', () {
    test('the database stays open while a lease is held', () async {
      // Arrange
      await initialize();
      final first = lease(TestModule(name: 'cart', migrations: const []));
      final second = lease(TestModule(name: 'notes', migrations: const []));

      // Act
      first.release();

      // Assert
      expect(Database.isInitialized.value, isTrue);
      expect(Database.leaseCount, 1);
      expect(second.database.select('SELECT 1'), hasLength(1));
    });

    test('the last release closes the database', () async {
      // Arrange
      await initialize();
      final first = lease(TestModule(name: 'cart', migrations: const []));
      final second = lease(TestModule(name: 'notes', migrations: const []));
      final database = first.database;
      first.release();

      // Act
      second.release();

      // Assert
      expect(Database.isInitialized.value, isFalse);
      expect(() => database.select('SELECT 1'), throwsA(anything));
    });

    test('a released lease refuses to give the database', () async {
      // Arrange
      await initialize();
      final taken = lease(TestModule(name: 'cart', migrations: const []));

      // Act
      taken.release();

      // Assert
      expect(taken.isReleased, isTrue);
      expect(() => taken.database, throwsA(isA<NotInitializedError>()));
    });

    test('releasing twice releases once', () async {
      // Arrange
      await initialize();
      final first = lease(TestModule(name: 'cart', migrations: const []));
      lease(TestModule(name: 'notes', migrations: const []));

      // Act
      first
        ..release()
        ..release();

      // Assert
      expect(Database.leaseCount, 1);
      expect(Database.isInitialized.value, isTrue);
    });

    test('initialize opens again after the last release', () async {
      // Arrange
      await initialize();
      lease(TestModule(name: 'cart', migrations: const [])).release();

      // Act
      await initialize();

      // Assert
      expect(Database.isInitialized.value, isTrue);
      lease(TestModule(name: 'cart', migrations: const []));
    });
  });
}
