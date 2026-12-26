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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:sqlite3/sqlite3.dart';

import '../support/scenario_support.dart';
import '../support/test_module.dart';

/// The table of these scenarios, with a column of each kind.
const String _createValues =
    'CREATE TABLE data_values (id INTEGER PRIMARY KEY, text TEXT, '
    'number REAL, whole INTEGER, bytes BLOB)';

/// The module of these scenarios, which creates its one table.
TestModule _dataModule() => TestModule(
  name: 'data',
  migrations: const [
    DatabaseMigration.sql([_createValues]),
  ],
);

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;
  late CommonDatabase database;

  setUp(() async {
    leases = LeaseTracker();
    folder = DatabaseFolder();
    final lease = await leases.open(module: _dataModule(), database: await folder.open());
    database = lease.database;
  });

  tearDown(() {
    leases.release();
    folder.delete();
  });

  Object? readBack({required String column, required Object? value}) {
    database.execute('INSERT INTO data_values ($column) VALUES (?)', [value]);
    return database.select('SELECT $column FROM data_values WHERE id = ?', [database.lastInsertRowId]).single[column];
  }

  test('a rollback keeps none of the transaction', () {
    // Arrange
    database
      ..execute('BEGIN')
      ..execute("INSERT INTO data_values (text) VALUES ('kept?')");

    // Act
    database.execute('ROLLBACK');

    // Assert
    expect(countRows(database: database, table: 'data_values'), 0);
  });

  test('savepoints nest and roll back one level', () {
    // Arrange
    database
      ..execute('SAVEPOINT outer_level')
      ..execute("INSERT INTO data_values (text) VALUES ('outer')")
      ..execute('SAVEPOINT inner_level')
      ..execute("INSERT INTO data_values (text) VALUES ('inner')");

    // Act
    database
      ..execute('ROLLBACK TO inner_level')
      ..execute('RELEASE outer_level');

    // Assert
    expect(database.select('SELECT text FROM data_values').map((row) => row['text']), ['outer']);
  });

  test('a transaction begun inside another is refused', () {
    // Arrange
    database.execute('BEGIN');
    addTearDown(() => database.execute('ROLLBACK'));

    // Act
    void begin() => database.execute('BEGIN');

    // Assert
    expect(begin, throwsA(isA<SqliteException>()));
  });

  test('a failed statement in a transaction keeps the rows before', () {
    // Arrange
    database
      ..execute('BEGIN')
      ..execute("INSERT INTO data_values (id, text) VALUES (1, 'first')");

    // Act
    void duplicate() => database.execute('INSERT INTO data_values (id) VALUES (1)');

    // Assert
    expect(duplicate, throwsA(isA<SqliteException>()));
    database.execute('COMMIT');
    expect(countRows(database: database, table: 'data_values'), 1);
  });

  test('a value that looks like SQL is stored as it is', () {
    // Arrange
    const value = "'); DROP TABLE data_values; --";

    // Act
    final stored = readBack(column: 'text', value: value);

    // Assert
    expect(stored, value);
    expect(hasTable(database: database, name: 'data_values'), isTrue);
  });

  test('every kind of text comes back as written', () {
    // Arrange
    const values = [
      '',
      'café naïve',
      '\u{1F600}\u{1F1EB}\u{1F1F7}\u{1F469}‍\u{1F4BB}',
      'مرحبا שלום',
      '漢字かなカナ',
      'a\u0000b',
      '\n\r\t\\%_',
    ];

    // Act
    final stored = values.map((value) => readBack(column: 'text', value: value)).toList();

    // Assert
    expect(stored, values);
  });

  test('a text of four million characters comes back whole', () {
    // Arrange
    final value = 'é\u{1F600}' * 2000000;

    // Act
    final stored = readBack(column: 'text', value: value);

    // Assert
    expect(stored, value);
  });

  test('a blob of 32 MiB comes back whole and stays encrypted', () {
    // Arrange
    final value = Uint8List(32 * 1024 * 1024);
    for (var index = 0; index < value.length; index++) {
      value[index] = index * 31 % 251;
    }

    // Act
    final stored = readBack(column: 'bytes', value: value);
    database.execute('PRAGMA wal_checkpoint(TRUNCATE)');

    // Assert
    expect(stored, value);
    expect(containsBytes(haystack: folder.bytes, needle: value.sublist(4096, 4160)), isFalse);
  });

  test('NULL comes back as null in every column', () {
    // Arrange
    const columns = ['text', 'number', 'whole', 'bytes'];

    // Act
    final stored = columns.map((column) => readBack(column: column, value: null)).toList();

    // Assert
    expect(stored, everyElement(isNull));
  });

  test('the limits of a 64-bit integer come back as written', () {
    // Arrange
    const values = [-9223372036854775808, 9223372036854775807, 0, -1];

    // Act
    final stored = values.map((value) => readBack(column: 'whole', value: value)).toList();

    // Assert
    expect(stored, values);
  });

  test('a NaN is stored as NULL by SQLite', () {
    // Arrange
    const value = double.nan;

    // Act
    final stored = readBack(column: 'number', value: value);

    // Assert
    expect(stored, isNull);
  });

  test('infinities and the smallest double come back as written', () {
    // Arrange
    const values = [double.infinity, double.negativeInfinity, 5e-324];

    // Act
    final stored = values.map((value) => readBack(column: 'number', value: value)).toList();

    // Assert
    expect(stored, values);
  });

  test('a disk full during a write keeps the rows before', () {
    // Arrange
    database.execute("INSERT INTO data_values (text) VALUES ('before')");
    final pages = database.select('PRAGMA page_count').single.values.single;
    database.execute('PRAGMA max_page_count = ${(pages! as int) + 1}');

    // Act
    void fill() => database.execute('INSERT INTO data_values (bytes) VALUES (zeroblob(1000000))');

    // Assert
    expect(
      fill,
      throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_FULL)),
    );
    expect(countRows(database: database, table: 'data_values'), 1);
  });

  test('the data survives closing and opening the file again', () async {
    // Arrange
    database.execute("INSERT INTO data_values (text) VALUES ('kept')");
    leases.release();

    // Act
    final lease = await leases.open(module: _dataModule(), database: await folder.open());

    // Assert
    expect(lease.database.select('SELECT text FROM data_values').single['text'], 'kept');
  });
}
