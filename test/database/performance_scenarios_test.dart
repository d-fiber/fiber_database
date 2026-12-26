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

import '../support/scenario_support.dart';
import '../support/test_module.dart';

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;

  setUp(() {
    leases = LeaseTracker();
    folder = DatabaseFolder();
  });

  tearDown(() {
    leases.release();
    folder.delete();
  });

  const createRows =
      'CREATE TABLE perf_rows (id INTEGER NOT NULL PRIMARY KEY, '
      'text TEXT NOT NULL, number INTEGER NOT NULL) STRICT';

  TestModule rowsModule() => TestModule(
    name: 'perf',
    migrations: const [
      DatabaseMigration.sql([createRows]),
    ],
  );

  Future<CommonDatabase> openRows() async =>
      (await leases.open(module: rowsModule(), database: await folder.open())).database;

  Duration time(void Function() work) {
    final stopwatch = Stopwatch()..start();
    work();
    return stopwatch.elapsed;
  }

  void insert({required CommonDatabase database, required int count}) {
    final statement = database.prepare('INSERT INTO perf_rows (text, number) VALUES (?, ?)');
    for (var index = 0; index < count; index++) {
      statement.execute(['row $index', index]);
    }
    statement.close();
  }

  test('a hundred thousand rows in one transaction take under 5 s', () async {
    // Arrange
    final database = await openRows();

    // Act
    final elapsed = time(() {
      database.execute('BEGIN');
      insert(database: database, count: 100000);
      database.execute('COMMIT');
    });

    // Assert
    expect(elapsed, lessThan(const Duration(seconds: 5)));
    expect(countRows(database: database, table: 'perf_rows'), 100000);
  });

  test('rows written in a transaction are faster than one by one', () async {
    // Arrange
    final database = await openRows();

    // Act
    final alone = time(() => insert(database: database, count: 5000));
    final together = time(() {
      database.execute('BEGIN');
      insert(database: database, count: 5000);
      database.execute('COMMIT');
    });

    // Assert
    expect(together, lessThan(alone));
    expect(alone, lessThan(const Duration(seconds: 10)));
  });

  test('opening an existing encrypted file takes under 250 ms', () async {
    // Arrange
    final first = await openRows();
    first.execute('BEGIN');
    insert(database: first, count: 50000);
    first.execute('COMMIT');
    leases.release();
    final stopwatch = Stopwatch()..start();

    // Act
    final database = await openRows();
    stopwatch.stop();

    // Assert
    expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 250)));
    expect(countRows(database: database, table: 'perf_rows'), 50000);
  });

  test('ten thousand reads by key take under 2 s', () async {
    // Arrange
    final database = await openRows();
    database.execute('BEGIN');
    insert(database: database, count: 10000);
    database.execute('COMMIT');
    final statement = database.prepare('SELECT text FROM perf_rows WHERE id = ?');
    addTearDown(statement.close);

    // Act
    final elapsed = time(() {
      for (var id = 1; id <= 10000; id++) {
        statement.select([id]);
      }
    });

    // Assert
    expect(elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('a module with a hundred steps migrates under 2 s', () async {
    // Arrange
    final module = TestModule(
      name: 'steps',
      migrations: [
        for (var index = 0; index < 100; index++)
          DatabaseMigration.sql([
            'CREATE TABLE steps_$index (id INTEGER NOT NULL PRIMARY KEY) STRICT',
            'CREATE INDEX steps_${index}_by_id ON steps_$index (id)',
          ]),
      ],
    );
    final database = await folder.open();
    final stopwatch = Stopwatch()..start();

    // Act
    await leases.open(module: module, database: database);
    stopwatch.stop();

    // Assert
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(Database.versionOf(module.name), 100);
  });
}
