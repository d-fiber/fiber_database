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
import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../support/scenario_support.dart';

/// The SQLite command line tool of the system, without encryption.
const String _plainSqlite = '/usr/bin/sqlite3';

void main() {
  late DatabaseFolder folder;

  setUp(() => folder = DatabaseFolder('e_security'));

  tearDown(() => folder.delete());

  Matcher failsWith(int code) =>
      throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', code));

  Future<void> writeSecret([String text = 'card declined']) => folder.write(
    (database) => database
      ..execute('CREATE TABLE secret_payments (holder_name TEXT, card_number TEXT)')
      ..execute(
        'CREATE INDEX secret_payments_by_card ON secret_payments '
        '(card_number)',
      )
      ..execute('INSERT INTO secret_payments VALUES (?, ?)', [text, '4970 1012 3456 7890']),
  );

  group('the bytes on disk', () {
    test('the plain SQLite of the system says the file is not a database', () async {
      // Arrange
      await writeSecret();

      // Act
      final result = Process.runSync(_plainSqlite, [folder.file.path, 'SELECT * FROM secret_payments']);

      // Assert
      expect(result.exitCode, isNot(0));
      expect('${result.stderr}', contains('file is not a database'));
      expect('${result.stdout}', isNot(contains('4970')));
    }, skip: File(_plainSqlite).existsSync() ? false : 'no SQLite command line tool on this machine');

    test('the names of the tables, columns and indexes are encrypted too', () async {
      // Arrange
      await writeSecret();

      // Act
      final bytes = folder.bytes;

      // Assert
      for (final name in const [
        'secret_payments',
        'holder_name',
        'card_number',
        'secret_payments_by_card',
        'CREATE TABLE',
      ]) {
        expect(
          containsBytes(haystack: bytes, needle: ascii.encode(name)),
          isFalse,
          reason: name,
        );
      }
    });

    test('a text outside ASCII is found neither in UTF-8 nor in UTF-16', () async {
      // Arrange
      const text = 'Données médicales ☕ 東京 🔐';
      await writeSecret(text);

      // Act
      final bytes = folder.bytes;

      // Assert
      expect(containsBytes(haystack: bytes, needle: utf8.encode(text)), isFalse);
      final utf16 = [
        for (final unit in text.codeUnits) ...[unit & 0xff, unit >> 8],
      ];
      expect(containsBytes(haystack: bytes, needle: utf16), isFalse);
      expect(containsBytes(haystack: bytes, needle: utf8.encode('Données')), isFalse);
    });

    test('a long text spilled on overflow pages is encrypted too', () async {
      // Arrange
      final text = 'overflow-marker ' * 2000;
      await writeSecret(text);

      // Act
      final bytes = folder.bytes;

      // Assert
      expect(containsBytes(haystack: bytes, needle: ascii.encode('overflow-marker')), isFalse);
    });

    test('two files of the same key and the same rows share no page', () async {
      // Arrange
      final other = DatabaseFolder('e_security_other');
      addTearDown(other.delete);
      await writeSecret();
      other.keys.key = folder.keys.key;
      await other.write(
        (database) => database
          ..execute(
            'CREATE TABLE secret_payments (holder_name TEXT, card_number '
            'TEXT)',
          )
          ..execute(
            'CREATE INDEX secret_payments_by_card ON secret_payments '
            '(card_number)',
          )
          ..execute('INSERT INTO secret_payments VALUES (?, ?)', ['card declined', '4970 1012 3456 7890']),
      );

      // Act
      final first = folder.bytes;
      final second = other.bytes;

      // Assert
      expect(first.length, second.length);
      expect(first.sublist(0, 16), isNot(second.sublist(0, 16)));
      const page = 4096;
      for (var start = 0; start < first.length; start += page) {
        expect(
          first.sublist(start, start + page),
          isNot(second.sublist(start, start + page)),
          reason: 'page ${start ~/ page}',
        );
      }
    });
  });

  group('the cipher', () {
    test('another valid key is refused, never read as garbage', () async {
      // Arrange
      await writeSecret();
      final database = sqlite3.open(folder.file.path);
      addTearDown(database.close);
      database
        ..execute("PRAGMA cipher = 'chacha20'")
        ..execute('PRAGMA kdf_iter = 1')
        ..execute("PRAGMA hexkey = '${DatabaseKey.generate().hex}'");

      // Act
      void read() => database.select('SELECT * FROM secret_payments');

      // Assert
      expect(read, failsWith(SqlError.SQLITE_NOTADB));
    });

    test('the file opened without a key is refused', () async {
      // Arrange
      await writeSecret();
      final database = sqlite3.open(folder.file.path);
      addTearDown(database.close);

      // Act
      void read() => database.select('SELECT * FROM sqlite_master');

      // Assert
      expect(read, failsWith(SqlError.SQLITE_NOTADB));
    });

    test('the key derivation runs once, the key being already random', () async {
      // Arrange
      final database = await folder.open();
      addTearDown(database.close);

      // Act
      final iterations = database.select('PRAGMA kdf_iter').single.values;

      // Assert
      expect(iterations.map((value) => '$value'), ['1']);
    });

    test('a removed row is overwritten in its page, not only unlinked', () async {
      // Arrange
      final database = await folder.open();
      addTearDown(database.close);

      // Act
      final secureDelete = database.select('PRAGMA secure_delete').single.values;

      // Assert
      expect(secureDelete, [1]);
    });

    test('the temporary tables and sorts stay in memory, never in a file '
        'the cipher does not cover', () async {
      // Arrange
      final database = await folder.open();
      addTearDown(database.close);

      // Act
      final store = database.select('PRAGMA temp_store').single.values;

      // Assert
      expect(store, [2]);
    });

    test('the file can take a new key in place, the write-ahead log on', () async {
      // Arrange
      await writeSecret();
      final database = await folder.open();
      final next = DatabaseKey.generate();

      // Act
      database
        ..execute("PRAGMA hexrekey = '${next.hex}'")
        ..close();

      // Assert
      folder.keys.key = next;
      final reopened = await folder.open();
      addTearDown(reopened.close);
      expect(reopened.select('SELECT holder_name FROM secret_payments').single[0], 'card declined');
      expect(folder.keys.key, next);
    });
  });

  group('the key', () {
    test('every byte value is as likely in a new key', () {
      // Arrange
      final counts = List<int>.filled(256, 0);

      // Act
      for (var index = 0; index < 4000; index++) {
        final hex = DatabaseKey.generate().hex;
        for (var at = 0; at < hex.length; at += 2) {
          counts[int.parse(hex.substring(at, at + 2), radix: 16)]++;
        }
      }

      // Assert
      // 4000 keys of 32 bytes: 500 of each value on average.
      expect(counts.reduce((a, b) => a < b ? a : b), greaterThan(380));
      expect(counts.reduce((a, b) => a > b ? a : b), lessThan(620));
    });

    test('a new key is 64 lowercase hexadecimal characters', () {
      // Arrange
      final pattern = RegExp(r'^[0-9a-f]{64}$');

      // Act
      final keys = [for (var index = 0; index < 100; index++) DatabaseKey.generate()];

      // Assert
      expect(keys.map((key) => key.hex), everyElement(matches(pattern)));
    });
  });

  group('the file in use elsewhere', () {
    test('a file locked by another connection fails to open and is kept, '
        'never taken for a lost key', () async {
      // Arrange
      await writeSecret();
      final before = folder.bytes;
      final key = folder.keys.key;
      final holder = await folder.open();
      addTearDown(holder.close);
      holder
        ..execute('PRAGMA locking_mode = EXCLUSIVE')
        ..execute("INSERT INTO secret_payments VALUES ('lock', 'lock')");

      // Act
      final opening = folder.open();

      // Assert
      await expectLater(opening, throwsA(isA<SqliteException>()));
      expect(folder.keys.key, key);
      expect(folder.file.existsSync(), isTrue);
      expect(folder.bytes.length, greaterThanOrEqualTo(before.length));
    });

    test('a journal left by an older file never reaches the new one', () async {
      // Arrange
      await writeSecret();
      final journal = File('${folder.file.path}-journal')
        ..writeAsBytesSync(Uint8List.fromList(List.filled(8192, 0xd9)));
      folder.keys.key = null;

      // Act
      final database = await folder.open();
      addTearDown(database.close);
      database
        ..execute('CREATE TABLE fresh (x INTEGER)')
        ..execute('INSERT INTO fresh VALUES (1)');

      // Assert
      expect(journal.existsSync(), isFalse);
      expect(countRows(database: database, table: 'fresh'), 1);
    });
  });
}
