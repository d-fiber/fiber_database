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
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/test_module.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late LeaseTracker leases;
  late DatabaseFolder folder;
  late Directory support;

  setUp(() {
    leases = LeaseTracker();
    folder = DatabaseFolder();
    support = Directory('${folder.directory.path}/Application Support');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'getApplicationSupportDirectory' ? support.path : null,
    );
  });

  tearDown(() {
    leases.releaseAll();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    folder.delete();
  });

  TestModule notes() => TestModule(
    name: 'notes',
    migrations: const [
      DatabaseMigration.sql(['CREATE TABLE notes_pages (text TEXT) STRICT']),
    ],
  );

  File appFile() => File('${support.path}/${Database.fileName}');

  Future<DatabaseLease> openApp() async => leases.track(await Database.open(module: notes(), keys: folder.keys));

  test('open creates the support folder and the encrypted file', () async {
    // Arrange
    final lease = await openApp();

    // Act
    lease.database
      ..execute("INSERT INTO notes_pages VALUES ('card declined')")
      ..execute('PRAGMA wal_checkpoint(TRUNCATE)');

    // Assert
    final bytes = appFile().readAsBytesSync();
    expect(bytes.sublist(0, 15), isNot(ascii.encode('SQLite format 3')));
    expect(containsBytes(haystack: bytes, needle: ascii.encode('card declined')), isFalse);
  });

  test('the data is read back after the last lease closed the file', () async {
    // Arrange
    final first = await Database.open(module: notes(), keys: folder.keys);
    first.database.execute("INSERT INTO notes_pages VALUES ('kept')");
    first.release();

    // Act
    final second = await openApp();

    // Assert
    expect(countRows(database: second.database, table: 'notes_pages'), 1);
  });

  test('a key store that refuses leaves the database closed', () async {
    // Arrange
    folder.keys.isRefusing = true;

    // Act
    final opening = Database.open(module: notes(), keys: folder.keys);

    // Assert
    await expectLater(opening, throwsA(isA<DatabaseKeyUnavailableError>()));
    expect(Database.isInitialized.value, isFalse);
    expect(appFile().existsSync(), isFalse);
  });

  test('an opening after the key store recovers succeeds', () async {
    // Arrange
    folder.keys.isRefusing = true;
    await expectLater(Database.open(module: notes(), keys: folder.keys), throwsA(anything));
    folder.keys.isRefusing = false;

    // Act
    final lease = await openApp();

    // Assert
    expect(hasTable(database: lease.database, name: 'notes_pages'), isTrue);
  });

  test('an open without recovery leaves a file it cannot read for the next launch', () async {
    // Arrange
    final first = await Database.open(module: notes(), keys: folder.keys);
    first.database
      ..execute("INSERT INTO notes_pages VALUES ('kept')")
      ..execute('PRAGMA wal_checkpoint(TRUNCATE)');
    first.release();
    final key = folder.keys.key;
    folder.keys.key = null;

    // Act
    final opening = Database.open(module: notes(), keys: folder.keys, isRecoveryAllowed: false);

    // Assert
    await expectLater(opening, throwsA(isA<DatabaseUnreadableException>()));
    expect(Database.isInitialized.value, isFalse);
    expect(Database.recovery.value, isNull);
    folder.keys.key = key;
    final lease = await openApp();
    expect(countRows(database: lease.database, table: 'notes_pages'), 1);
  });

  test('foreign keys are set on the file', () async {
    // Arrange
    final lease = await openApp();

    // Act
    final foreignKeys = lease.database.select('PRAGMA foreign_keys').single;

    // Assert
    expect(foreignKeys.values.single, 1);
  });
}
