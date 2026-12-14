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
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';

/// A key store that reads no key and refuses each write, as a keyring that
/// is locked for writing.
final class _WriteRefusingKeyStore implements DatabaseKeyStore {
  _WriteRefusingKeyStore();

  @override
  Future<DatabaseKey?> read() async => null;

  @override
  Future<void> write(DatabaseKey key) async => throw StateError('Locked.');

  @override
  Future<void> delete() async => throw StateError('Locked.');

  @override
  DatabaseKeyStore named(KeyName name) => _WriteRefusingKeyStore();
}

void main() {
  late DatabaseFolder folder;

  setUp(() => folder = DatabaseFolder());

  tearDown(() => folder.delete());

  Future<void> writeSecret() => folder.write(
    (database) => database
      ..execute('CREATE TABLE notes (text TEXT)')
      ..execute("INSERT INTO notes VALUES ('card declined')"),
  );

  test('the first opening keeps a new key in the store', () async {
    // Arrange
    final database = await folder.open();

    // Act
    database.close();

    // Assert
    expect(folder.keys.key, isNotNull);
    expect(folder.file.existsSync(), isTrue);
  });

  test('a store that refuses to read leaves the file untouched', () async {
    // Arrange
    await writeSecret();
    final before = folder.bytes;
    folder.keys.isRefusing = true;

    // Act
    final opening = folder.open();

    // Assert
    await expectLater(
      opening,
      throwsA(isA<DatabaseKeyUnavailableError>().having((error) => error.cause, 'cause', isA<StateError>())),
    );
    expect(folder.bytes, before);
  });

  test('the file reads again once the store accepts again', () async {
    // Arrange
    await writeSecret();
    folder.keys.isRefusing = true;
    await expectLater(folder.open(), throwsA(anything));
    folder.keys.isRefusing = false;

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(countRows(database: database, table: 'notes'), 1);
  });

  test('a store that refuses the first key creates no file', () async {
    // Arrange
    folder.keys.isRefusing = true;

    // Act
    final opening = folder.open();

    // Assert
    await expectLater(opening, throwsA(isA<DatabaseKeyUnavailableError>()));
    expect(folder.file.existsSync(), isFalse);
    expect(folder.keys.key, isNull);
  });

  test('a store that refuses to write stops with a setup error', () async {
    // Arrange
    final keys = _WriteRefusingKeyStore();

    // Act
    final opening = openEncryptedDatabase(file: folder.file, keys: keys);

    // Assert
    await expectLater(opening, throwsA(isA<DatabaseKeyUnavailableError>()));
    expect(folder.file.existsSync(), isFalse);
  });

  test('a lost key deletes the old data and keeps a new key', () async {
    // Arrange
    await writeSecret();
    final lost = folder.keys.key;
    folder.keys.key = null;

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(folder.keys.key, isNotNull);
    expect(folder.keys.key, isNot(lost));
    expect(hasTable(database: database, name: 'notes'), isFalse);
  });

  test('a key of another file deletes the old data', () async {
    // Arrange
    await writeSecret();
    final foreign = DatabaseKey.generate();
    folder.keys.key = foreign;

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(folder.keys.key, isNot(foreign));
    expect(hasTable(database: database, name: 'notes'), isFalse);
  });

  test('a kept key with no file starts a file with that key', () async {
    // Arrange
    final kept = DatabaseKey.generate();
    folder.keys.key = kept;

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(folder.keys.key, kept);
    expect(folder.file.existsSync(), isTrue);
  });

  test('a key written in capitals still opens the file', () async {
    // Arrange
    await writeSecret();
    folder.keys.key = DatabaseKey.tryParse(folder.keys.key!.hex.toUpperCase());

    // Act
    final database = await folder.open();
    addTearDown(database.close);

    // Assert
    expect(countRows(database: database, table: 'notes'), 1);
  });

  test('a text that would end the key pragma is never a key', () {
    // Arrange
    final values = [
      "${'a' * 63}'",
      "'; ATTACH DATABASE 'x' AS y; --",
      '${'a' * 64}\n',
      '${'a' * 64} ',
      'g' * 64,
      'a' * 65,
    ];

    // Act
    final keys = values.map(DatabaseKey.tryParse);

    // Assert
    expect(keys, everyElement(isNull));
  });

  test('every new key is different', () {
    // Arrange
    const count = 1000;

    // Act
    final keys = {for (var index = 0; index < count; index++) DatabaseKey.generate()};

    // Assert
    expect(keys, hasLength(count));
  });
}
