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

import 'dart:io';
import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../support/scenario_support.dart';

void main() {
  late DatabaseFolder folder;

  setUp(() => folder = DatabaseFolder());

  tearDown(() => folder.delete());

  Future<void> writeRows() => folder.write((database) {
    database.execute('CREATE TABLE notes (text TEXT)');
    for (var index = 0; index < 2000; index++) {
      database.execute('INSERT INTO notes VALUES (?)', ['note $index' * 10]);
    }
  });

  Matcher sqliteError(int resultCode) =>
      isA<SqliteException>().having((error) => error.resultCode, 'resultCode', resultCode);

  test('a damaged first page starts a new file with a new key', () async {
    // Arrange
    await writeRows();
    final key = folder.keys.key;
    final bytes = Uint8List.fromList(folder.bytes);
    bytes[100] ^= 0xff;
    folder.file.writeAsBytesSync(bytes);

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(hasTable(database: database, name: 'notes'), isFalse);
    expect(folder.keys.key, isNot(key));
  });

  test('a damaged data page opens, and only its reads fail', () async {
    // Arrange
    await writeRows();
    final bytes = Uint8List.fromList(folder.bytes);
    bytes[bytes.length ~/ 2] ^= 0xff;
    folder.file.writeAsBytesSync(bytes);
    final database = await folder.open();
    addTearDown(database.close);

    // Act
    void read() => database.select('SELECT count(*) FROM notes');

    // Assert
    expect(read, throwsA(sqliteError(SqlError.SQLITE_CORRUPT)));
  });

  test('a file cut in half starts a new file rather than failing', () async {
    // Arrange
    await writeRows();
    final bytes = folder.bytes;
    folder.file.writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(hasTable(database: database, name: 'notes'), isFalse);
    database.execute('CREATE TABLE notes (text TEXT)');
  });

  test('a file cut to a few bytes starts a new file', () async {
    // Arrange
    await writeRows();
    folder.file.writeAsBytesSync(folder.bytes.sublist(0, 100));

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(hasTable(database: database, name: 'notes'), isFalse);
  });

  test('an empty file opens as a new database with the kept key', () async {
    // Arrange
    await writeRows();
    final key = folder.keys.key;
    folder.file.writeAsBytesSync(const []);

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(folder.keys.key, key);
    expect(hasTable(database: database, name: 'notes'), isFalse);
  });

  test('a file of another format starts a new file', () async {
    // Arrange
    folder.keys.key = DatabaseKey.generate();
    folder.file.writeAsStringSync('{"not": "a database"}' * 500);

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(database.select('SELECT count(*) FROM sqlite_master'), hasLength(1));
  });

  test('a read-only file opens, and only its writes fail', () async {
    // Arrange
    await writeRows();
    Process.runSync('chmod', ['444', folder.file.path]);
    final database = await folder.open();
    addTearDown(database.close);

    // Act
    void write() => database.execute("INSERT INTO notes VALUES ('more')");

    // Assert
    expect(write, throwsA(sqliteError(SqlError.SQLITE_READONLY)));
    expect(database.select('SELECT count(*) AS total FROM notes').single['total'], 2000);
  });

  test('a folder that cannot be written refuses a new file', () async {
    // Arrange
    Process.runSync('chmod', ['555', folder.directory.path]);

    // Act
    final opening = folder.open();

    // Assert
    await expectLater(opening, throwsA(sqliteError(SqlError.SQLITE_CANTOPEN)));
  });

  test('a missing folder refuses a new file', () async {
    // Arrange
    final file = File('${folder.directory.path}/missing/app.sqlite');

    // Act
    final opening = openEncryptedDatabase(file: file, keys: folder.keys);

    // Assert
    await expectLater(opening, throwsA(sqliteError(SqlError.SQLITE_CANTOPEN)));
  });

  test('a folder in place of the file is refused and kept', () async {
    // Arrange
    Directory(folder.file.path).createSync();

    // Act
    final opening = folder.open();

    // Assert
    await expectLater(opening, throwsA(sqliteError(SqlError.SQLITE_CANTOPEN)));
    expect(Directory(folder.file.path).existsSync(), isTrue);
  });

  test('a path with spaces, accents and emoji works', () async {
    // Arrange
    final parent = Directory('${folder.directory.path}/Mes données 漢字 \u{1F600}')..createSync();
    final file = File('${parent.path}/app data.sqlite');

    // Act
    final database = await openEncryptedDatabase(file: file, keys: folder.keys);
    database
      ..execute('CREATE TABLE notes (text TEXT)')
      ..close();

    // Assert
    expect(file.existsSync(), isTrue);
  });

  test('a file deleted while open keeps working until it closes', () async {
    // Arrange
    await writeRows();
    final key = folder.keys.key;
    final database = await folder.open();
    for (final suffix in const ['', '-wal', '-shm']) {
      File('${folder.file.path}$suffix').deleteSync();
    }

    // Act
    database.execute("INSERT INTO notes VALUES ('after')");
    final rows = database.select('SELECT count(*) AS total FROM notes');
    database.close();
    final reopened = await folder.open();
    addTearDown(reopened.close);

    // Assert
    expect(rows.single['total'], 2001);
    expect(hasTable(database: reopened, name: 'notes'), isFalse);
    expect(folder.keys.key, key);
  });
}
