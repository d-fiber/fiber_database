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
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../support/scenario_support.dart';

void main() {
  late DatabaseFolder folder;

  setUp(() => folder = DatabaseFolder());

  tearDown(() => folder.delete());

  Future<void> writeSecret() => folder.write(
    (database) => database
      ..execute('CREATE TABLE notes (text TEXT)')
      ..execute("INSERT INTO notes VALUES ('card declined')"),
  );

  test('the SQLite of the tests is SQLite3MultipleCiphers', () {
    // Arrange
    final database = sqlite3.openInMemory();
    addTearDown(database.close);

    // Act
    final version = database.select('SELECT sqlite3mc_version() AS v').single;

    // Assert
    expect(version['v'], contains('SQLite3 Multiple Ciphers'));
  });

  test('an opened file uses the ChaCha20 cipher', () async {
    // Arrange
    final database = await folder.open();
    addTearDown(database.close);

    // Act
    final cipher = database.select('PRAGMA cipher').single.values.single;

    // Assert
    expect(cipher, 'chacha20');
  });

  test('the file does not start with the plain SQLite header', () async {
    // Arrange
    await writeSecret();

    // Act
    final header = folder.bytes.sublist(0, 16);

    // Assert
    expect(header, isNot(ascii.encode('SQLite format 3\u0000')));
  });

  test('the write-ahead log holds none of the text either', () async {
    // Arrange
    final database = await folder.open();
    addTearDown(database.close);
    database
      ..execute('CREATE TABLE notes (text TEXT)')
      ..execute("INSERT INTO notes VALUES ('card declined')");

    // Act
    final log = folder.wal.readAsBytesSync();

    // Assert
    expect(log, isNotEmpty);
    expect(containsBytes(haystack: log, needle: ascii.encode('card declined')), isFalse);
  });

  test('the file never holds its own key', () async {
    // Arrange
    await writeSecret();

    // Act
    final key = folder.keys.key!.hex;

    // Assert
    expect(containsBytes(haystack: folder.bytes, needle: ascii.encode(key)), isFalse);
  });

  test('the file opens with the cipher settings written down', () async {
    // Arrange
    await writeSecret();
    final uri = Uri.file(folder.file.path)
        .replace(queryParameters: {'cipher': 'chacha20', 'kdf_iter': '1', 'hexkey': folder.keys.key!.hex});

    // Act
    final database = sqlite3.open(uri.toString(), uri: true);
    addTearDown(database.close);

    // Assert
    expect(database.select('SELECT text FROM notes').single['text'], 'card declined');
  });

  test('the file refuses the default key derivation', () async {
    // Arrange
    await writeSecret();
    final database = sqlite3.open(folder.file.path);
    addTearDown(database.close);
    database.execute("PRAGMA hexkey = '${folder.keys.key!.hex}'");

    // Act
    void read() => database.select('SELECT text FROM notes');

    // Assert
    expect(
      read,
      throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_NOTADB)),
    );
  });

  test('a changed byte in a data page is refused, not read', () async {
    // Arrange
    await folder.write((database) {
      database.execute('CREATE TABLE notes (text TEXT)');
      for (var index = 0; index < 500; index++) {
        database.execute('INSERT INTO notes VALUES (?)', ['note $index' * 20]);
      }
    });
    final bytes = Uint8List.fromList(folder.bytes);
    bytes[bytes.length - 2000] ^= 0x01;
    folder.file.writeAsBytesSync(bytes);
    final database = await folder.open();
    addTearDown(database.close);

    // Act
    void read() => database.select('SELECT text FROM notes');

    // Assert
    expect(
      read,
      throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_CORRUPT)),
    );
  });

  test('two installs never share a key', () async {
    // Arrange
    final other = DatabaseFolder();
    addTearDown(other.delete);
    await writeSecret();

    // Act
    (await other.open()).close();

    // Assert
    expect(other.keys.key, isNot(folder.keys.key));
  });
}
