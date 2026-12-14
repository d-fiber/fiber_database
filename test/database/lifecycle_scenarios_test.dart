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
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../support/scenario_support.dart';
import '../support/test_module.dart';

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.releaseAll());

  TestModule notes() => TestModule(
    name: 'notes',
    migrations: const [
      DatabaseMigration.sql(['CREATE TABLE notes_pages (id INTEGER) STRICT']),
    ],
  );

  test('fifty modules opening at once share one database', () async {
    // Arrange
    final modules = [
      for (var index = 0; index < 50; index++)
        TestModule(
          name: 'module_$index',
          migrations: [
            DatabaseMigration.sql(['CREATE TABLE module_${index}_rows (id INTEGER) STRICT']),
          ],
        ),
    ];
    final database = sqlite3.openInMemory();

    // Act
    final taken = await Future.wait([for (final module in modules) leases.open(module: module, database: database)]);

    // Assert
    expect(taken.map((lease) => lease.database).toSet(), hasLength(1));
    expect(Database.leaseCount, 50);
    for (final module in modules) {
      expect(Database.versionOf(module.name), 1);
    }
  });

  test('only the database of the first opening is kept', () async {
    // Arrange
    final first = sqlite3.openInMemory();
    final second = sqlite3.openInMemory();
    addTearDown(second.close);

    // Act
    final taken = await Future.wait([
      leases.open(module: notes(), database: first),
      leases.open(
        module: TestModule(name: 'cart', migrations: const []),
        database: second,
      ),
    ]);

    // Assert
    expect(taken.last.database, same(first));
  });

  test('every opening waiting on a failed one gets its error', () async {
    // Arrange
    final closed = sqlite3.openInMemory()..close();

    // Act
    final openings = [
      Database.open(module: notes(), database: closed),
      Database.open(
        module: TestModule(name: 'cart', migrations: const []),
      ),
    ];

    // Assert
    for (final opening in openings) {
      await expectLater(opening, throwsA(isA<StateError>()));
    }
    expect(Database.isInitialized.value, isFalse);
    expect(Database.leaseCount, 0);
  });

  test('an opening after a failed one opens the database', () async {
    // Arrange
    final closed = sqlite3.openInMemory()..close();
    await expectLater(Database.open(module: notes(), database: closed), throwsA(anything));

    // Act
    final lease = await leases.open(module: notes(), database: sqlite3.openInMemory());

    // Assert
    expect(hasTable(database: lease.database, name: 'notes_pages'), isTrue);
  });

  test('the last release then an opening gives a new database', () async {
    // Arrange
    final first = await Database.open(module: notes(), database: sqlite3.openInMemory());
    final old = first.database;
    first.release();

    // Act
    final second = await leases.open(module: notes(), database: sqlite3.openInMemory());

    // Assert
    expect(second.database, isNot(same(old)));
    expect(hasTable(database: second.database, name: 'notes_pages'), isTrue);
  });

  test('a lease asked after the last release is a setup error', () async {
    // Arrange
    (await Database.open(module: notes(), database: sqlite3.openInMemory())).release();

    // Act
    void take() => Database.lease(notes());

    // Assert
    expect(take, throwsA(isA<DatabaseNotInitializedError>()));
  });

  test('a version asked while closed is a setup error', () {
    // Arrange
    final name = ModuleName('notes');

    // Act
    void read() => Database.versionOf(name);

    // Assert
    expect(read, throwsA(isA<DatabaseNotInitializedError>()));
  });

  test('a database kept past the last release refuses to run', () async {
    // Arrange
    final lease = await Database.open(module: notes(), database: sqlite3.openInMemory());
    final kept = lease.database;

    // Act
    lease.release();

    // Assert
    expect(() => kept.select('SELECT 1'), throwsA(isA<StateError>()));
  });

  test('a cursor read past the last release stops early', () async {
    // Arrange
    final lease = await Database.open(module: notes(), database: sqlite3.openInMemory());
    lease.database.execute(
      'WITH RECURSIVE n(id) AS (SELECT 1 UNION ALL SELECT id + 1 FROM n '
      'WHERE id < 100) INSERT INTO notes_pages SELECT id FROM n',
    );
    final cursor = lease.database.prepare('SELECT id FROM notes_pages').iterateWith(const StatementParameters.empty())
      ..moveNext();

    // Act
    lease.release();

    // Assert
    expect(cursor.moveNext(), isFalse);
  });

  test('a file left open by a hot restart does not block the new one', () async {
    // Arrange
    final folder = DatabaseFolder();
    addTearDown(folder.delete);
    final leaked = await folder.open();
    addTearDown(leaked.close);

    // Act
    final lease = await leases.open(module: notes(), database: await folder.open());
    lease.database.execute('INSERT INTO notes_pages VALUES (1)');

    // Assert
    expect(countRows(database: leaked, table: 'notes_pages'), 1);
  });

  test('a module closing the database itself breaks the others', () async {
    // Arrange
    final cart = await leases.open(
      module: TestModule(name: 'cart', migrations: const []),
      database: sqlite3.openInMemory(),
    );
    final other = await leases.open(module: notes());

    // Act
    other.database.close();

    // Assert
    expect(() => cart.database.select('SELECT 1'), throwsA(isA<StateError>()));
  });
}
