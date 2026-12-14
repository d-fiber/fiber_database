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

import 'dart:convert';
import 'dart:io';

import 'package:fiber_database/fiber_database.dart';
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory folder;
  late File file;
  late MemoryKeyStore keys;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('database');
    file = File('${folder.path}/app.sqlite');
    keys = MemoryKeyStore();
  });

  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> writeSecret() async {
    (await openEncryptedDatabase(file: file, keys: keys))
      ..execute('CREATE TABLE notes (text TEXT)')
      ..execute("INSERT INTO notes VALUES ('card declined')")
      ..execute('PRAGMA wal_checkpoint(TRUNCATE)')
      ..close();
  }

  test('the file holds none of its text', () async {
    // Arrange
    await writeSecret();

    // Act
    final bytes = latin1.decode(file.readAsBytesSync());

    // Assert
    expect(bytes, isNot(contains('card declined')));
  });

  test('the file cannot be read without the key', () async {
    // Arrange
    await writeSecret();
    final database = sqlite3.open(file.path);
    addTearDown(database.close);

    // Act
    Object? failure;
    try {
      database.select('SELECT * FROM notes');
    } on SqliteException catch (error) {
      failure = error;
    }

    // Assert
    expect(failure, isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_NOTADB));
  });

  test('the file reads again with its key', () async {
    // Arrange
    await writeSecret();

    // Act
    final database = await openEncryptedDatabase(file: file, keys: keys);
    addTearDown(database.close);

    // Assert
    expect(database.select('SELECT text FROM notes').single['text'], 'card declined');
  });

  test('a lost key starts a new file with a new key', () async {
    // Arrange
    await writeSecret();
    final lost = keys.key;
    keys.key = null;

    // Act
    final database = await openEncryptedDatabase(file: file, keys: keys);
    addTearDown(database.close);

    // Assert
    expect(keys.key, isNot(lost));
    expect(database.select("SELECT name FROM sqlite_master WHERE name = 'notes'"), isEmpty);
  });

  test('a file written without encryption starts again encrypted', () async {
    // Arrange
    sqlite3.open(file.path)
      ..execute('CREATE TABLE notes (text TEXT)')
      ..close();
    keys.key = DatabaseKey.generate();

    // Act
    final database = await openEncryptedDatabase(file: file, keys: keys);
    addTearDown(database.close);

    // Assert
    expect(database.select("SELECT name FROM sqlite_master WHERE name = 'notes'"), isEmpty);
  });

  test('a key store that refuses the key stops with a setup error', () async {
    // Arrange
    keys.isRefusing = true;

    // Act
    final opening = openEncryptedDatabase(file: file, keys: keys);

    // Assert
    await expectLater(opening, throwsA(isA<DatabaseKeyUnavailableError>()));
  });
}
