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

import '../../support/scenario_support.dart';
import '../../support/test_module.dart';

/// A module whose list of migrations is built anew on each read, and
/// counts those reads.
final class _BuildingModule extends DatabaseModule {
  int reads = 0;

  _BuildingModule();

  @override
  ModuleName get name => ModuleName('built');

  @override
  List<DatabaseMigration> get migrations {
    reads++;
    return [
      const DatabaseMigration.sql(['CREATE TABLE built_a (id INTEGER)']),
      const DatabaseMigration.sql(['CREATE TABLE built_b (id INTEGER)']),
    ];
  }
}

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;

  setUp(() {
    leases = LeaseTracker();
    folder = DatabaseFolder();
  });

  tearDown(() {
    leases.releaseAll();
    folder.delete();
  });

  DatabaseMigration create(String table) => DatabaseMigration.sql(['CREATE TABLE $table (id INTEGER) STRICT']);

  Future<DatabaseLease> openFile(DatabaseModule module) async =>
      leases.open(module: module, database: await folder.open());

  test('a module added in a later version leaves the others alone', () async {
    // Arrange
    final cart = TestModule(name: 'cart', migrations: [create('cart_items')]);
    final first = await Database.open(module: cart, database: await folder.open());
    first.database.execute('INSERT INTO cart_items VALUES (1)');
    first.release();

    // Act
    await openFile(cart);
    final notes = await leases.open(
      module: TestModule(name: 'notes', migrations: [create('notes_a')]),
    );

    // Assert
    expect(Database.versionOf(cart.name), 1);
    expect(Database.versionOf(ModuleName('notes')), 1);
    expect(countRows(database: notes.database, table: 'cart_items'), 1);
  });

  test('a module several versions behind runs every missing step', () async {
    // Arrange
    final steps = [for (var index = 0; index < 6; index++) create('cart_$index')];
    (await Database.open(
      module: TestModule(name: 'cart', migrations: steps.sublist(0, 1)),
      database: await folder.open(),
    )).release();

    // Act
    final lease = await openFile(TestModule(name: 'cart', migrations: steps));

    // Assert
    expect(Database.versionOf(ModuleName('cart')), 6);
    for (var index = 0; index < 6; index++) {
      expect(hasTable(database: lease.database, name: 'cart_$index'), isTrue);
    }
  });

  test('a step that throws in the middle keeps the version before', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    await leases.open(
      module: TestModule(name: 'cart', migrations: [create('cart_0')]),
      database: database,
    );
    final broken = TestModule(
      name: 'cart',
      migrations: [
        create('cart_0'),
        create('cart_1'),
        DatabaseMigration.code((database) => throw const FormatException('bad')),
        create('cart_3'),
      ],
    );

    // Act
    void take() => Database.lease(broken);

    // Assert
    expect(
      take,
      throwsA(
        isA<DatabaseMigrationError>()
            .having((error) => error.version, 'version', 3)
            .having((error) => error.cause, 'cause', isA<FormatException>()),
      ),
    );
    expect(Database.versionOf(broken.name), 1);
    expect(hasTable(database: database, name: 'cart_1'), isFalse);
    expect(database.autocommit, isTrue);
  });

  test('a fixed migration runs on the next lease', () async {
    // Arrange
    await leases.open(
      module: TestModule(name: 'notes', migrations: const []),
      database: sqlite3.openInMemory(),
    );
    expect(
      () => Database.lease(TestModule(name: 'cart', migrations: [create('cart_0'), create('cart_0')])),
      throwsA(isA<DatabaseMigrationError>()),
    );

    // Act
    leases.track(Database.lease(TestModule(name: 'cart', migrations: [create('cart_0'), create('cart_1')])));

    // Assert
    expect(Database.versionOf(ModuleName('cart')), 2);
  });

  test('a migration that fills the disk keeps nothing', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    final notes = await leases.open(
      module: TestModule(name: 'notes', migrations: const []),
      database: database,
    );
    final pages = database.select('PRAGMA page_count').single.values.single;
    database.execute('PRAGMA max_page_count = ${(pages! as int) + 2}');
    final big = TestModule(
      name: 'big',
      migrations: [
        create('big_rows'),
        const DatabaseMigration.sql([
          'CREATE TABLE big_blobs (data BLOB)',
          'INSERT INTO big_blobs VALUES (zeroblob(1000000))',
        ]),
      ],
    );

    // Act
    void take() => Database.lease(big);

    // Assert
    expect(
      take,
      throwsA(
        isA<DatabaseMigrationError>().having(
          (error) => error.cause,
          'cause',
          isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_FULL),
        ),
      ),
    );
    expect(hasTable(database: notes.database, name: 'big_rows'), isFalse);
    expect(Database.versionOf(big.name), 0);
  });

  test('an older build on a newer file closes the file it opened', () async {
    // Arrange
    (await Database.open(
      module: TestModule(name: 'cart', migrations: [create('cart_0'), create('cart_1')]),
      database: await folder.open(),
    )).release();

    // Act
    final opening = Database.open(
      module: TestModule(name: 'cart', migrations: [create('cart_0')]),
      database: await folder.open(),
    );

    // Assert
    await expectLater(
      opening,
      throwsA(
        isA<DatabaseDowngradeError>()
            .having((error) => error.stored, 'stored', 2)
            .having((error) => error.known, 'known', 1),
      ),
    );
    expect(Database.isInitialized.value, isFalse);
  });

  test('a module removed from the app leaves its tables behind', () async {
    // Arrange
    (await Database.open(
      module: TestModule(name: 'cart', migrations: [create('cart_items')]),
      database: await folder.open(),
    )).release();

    // Act
    final notes = await openFile(TestModule(name: 'notes', migrations: const []));

    // Assert
    expect(hasTable(database: notes.database, name: 'cart_items'), isTrue);
    expect(Database.versionOf(ModuleName('cart')), 1);
  });

  test('two packages with one module name share its version', () async {
    // Arrange
    await leases.open(
      module: TestModule(name: 'shared', migrations: [create('shared_a')]),
      database: sqlite3.openInMemory(),
    );

    // Act
    final other = await leases.open(
      module: TestModule(name: 'shared', migrations: [create('shared_b')]),
    );

    // Assert
    expect(hasTable(database: other.database, name: 'shared_b'), isFalse);
  });

  test('a table already created by another module fails the migration', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    await leases.open(
      module: TestModule(name: 'cart', migrations: [create('cart_items')]),
      database: database,
    );

    // Act
    void take() => Database.lease(TestModule(name: 'thief', migrations: [create('cart_items')]));

    // Assert
    expect(take, throwsA(isA<DatabaseMigrationError>()));
    expect(Database.versionOf(ModuleName('cart')), 1);
  });

  test('a lease taken inside an open transaction leaves it open', () async {
    // Arrange
    final cart = await leases.open(
      module: TestModule(name: 'cart', migrations: [create('cart_items')]),
      database: sqlite3.openInMemory(),
    );
    cart.database
      ..execute('BEGIN')
      ..execute('INSERT INTO cart_items VALUES (1)');

    // Act
    void take() => Database.lease(TestModule(name: 'notes', migrations: [create('notes_a')]));

    // Assert
    expect(
      take,
      throwsA(isA<DatabaseTransactionOpenError>().having((error) => error.module, 'module', ModuleName('notes'))),
    );
    expect(cart.database.autocommit, isFalse);
    cart.database.execute('COMMIT');
    expect(countRows(database: cart.database, table: 'cart_items'), 1);
  });

  test('a lease with nothing to migrate is fine inside a transaction', () async {
    // Arrange
    final cart = await leases.open(
      module: TestModule(name: 'cart', migrations: [create('cart_items')]),
      database: sqlite3.openInMemory(),
    );
    cart.database.execute('BEGIN');
    addTearDown(() => cart.database.execute('ROLLBACK'));

    // Act
    final again = leases.track(Database.lease(TestModule(name: 'cart', migrations: [create('cart_items')])));

    // Assert
    expect(again.isReleased, isFalse);
  });

  test('a step that commits on its own is refused', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    await leases.open(
      module: TestModule(name: 'notes', migrations: const []),
      database: database,
    );
    final module = TestModule(
      name: 'cart',
      migrations: [
        DatabaseMigration.code(
          (database) => database
            ..execute('CREATE TABLE cart_items (id INTEGER)')
            ..execute('COMMIT'),
        ),
      ],
    );

    // Act
    void take() => Database.lease(module);

    // Assert
    expect(take, throwsA(isA<DatabaseMigrationError>().having((error) => error.version, 'version', 1)));
    expect(Database.versionOf(module.name), 0);
    expect(database.autocommit, isTrue);
  });

  test('a step that opens a lease of another module is refused', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    await leases.open(
      module: TestModule(name: 'notes', migrations: const []),
      database: database,
    );
    final module = TestModule(
      name: 'cart',
      migrations: [
        DatabaseMigration.code(
          (database) => Database.lease(TestModule(name: 'inner', migrations: [create('inner_a')])),
        ),
      ],
    );

    // Act
    void take() => Database.lease(module);

    // Assert
    expect(
      take,
      throwsA(
        isA<DatabaseMigrationError>().having((error) => error.cause, 'cause', isA<DatabaseTransactionOpenError>()),
      ),
    );
    expect(Database.leaseCount, 1);
    expect(database.autocommit, isTrue);
  });

  test('a module building its migrations on each read is read once', () async {
    // Arrange
    final module = _BuildingModule();

    // Act
    await leases.open(module: module, database: sqlite3.openInMemory());

    // Assert
    expect(module.reads, 1);
    expect(Database.versionOf(module.name), 2);
  });

  test('foreign keys are enforced in every module', () async {
    // Arrange
    const createItems =
        'CREATE TABLE shop_items (cart_id INTEGER NOT NULL '
        'REFERENCES shop_carts (id)) STRICT';
    final lease = await leases.open(
      module: TestModule(
        name: 'shop',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE shop_carts (id INTEGER NOT NULL PRIMARY KEY) STRICT', createItems]),
        ],
      ),
      database: sqlite3.openInMemory(),
    );

    // Act
    void insert() => lease.database.execute('INSERT INTO shop_items VALUES (404)');

    // Assert
    expect(
      insert,
      throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_CONSTRAINT)),
    );
  });

  test('a code step sees the tables of the steps before it', () async {
    // Arrange
    final seen = <bool>[];
    final module = TestModule(
      name: 'cart',
      migrations: [
        create('cart_items'),
        DatabaseMigration.code((CommonDatabase database) => seen.add(hasTable(database: database, name: 'cart_items'))),
      ],
    );

    // Act
    await leases.open(module: module, database: sqlite3.openInMemory());

    // Assert
    expect(seen, [true]);
  });
}
