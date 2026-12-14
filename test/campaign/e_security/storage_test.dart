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
import 'dart:math';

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
    folder = DatabaseFolder('e_storage');
    support = Directory('${folder.directory.path}/Données de l’app 🗄');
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

  Object? pragma({required DatabaseLease lease, required String name}) =>
      lease.database.select('PRAGMA $name').single.values.single;

  group('the settings of the file the app opens', () {
    test('every setting the README promises is on', () async {
      // Arrange
      final lease = await openApp();

      // Act
      final settings = {
        for (final name in const [
          'journal_mode',
          'synchronous',
          'foreign_keys',
          'temp_store',
          'secure_delete',
          'cipher',
        ])
          name: '${pragma(lease: lease, name: name)}',
      };

      // Assert
      expect(settings, {
        'journal_mode': 'wal',
        'synchronous': '1',
        'foreign_keys': '1',
        'temp_store': '2',
        'secure_delete': '1',
        'cipher': 'chacha20',
      });
    });

    test('the file lives in a folder whose name has spaces, accents and '
        'emoji, and is encrypted there', () async {
      // Arrange
      final lease = await openApp();

      // Act
      lease.database
        ..execute("INSERT INTO notes_pages VALUES ('in the folder')")
        ..execute('PRAGMA wal_checkpoint(TRUNCATE)');

      // Assert
      expect(appFile().existsSync(), isTrue);
      expect(containsBytes(haystack: appFile().readAsBytesSync(), needle: ascii.encode('in the folder')), isFalse);
    });

    test('a delete keeps the size of the file, and VACUUM gives the space '
        'back, still encrypted', () async {
      // Arrange
      final lease = await openApp();
      lease.database.execute('BEGIN');
      for (var index = 0; index < 2000; index++) {
        lease.database.execute('INSERT INTO notes_pages VALUES (?)', ['page $index ' * 50]);
      }
      lease.database
        ..execute('COMMIT')
        ..execute('PRAGMA wal_checkpoint(TRUNCATE)');
      final full = appFile().lengthSync();

      // Act
      lease.database
        ..execute('DELETE FROM notes_pages')
        ..execute('PRAGMA wal_checkpoint(TRUNCATE)');
      final afterDelete = appFile().lengthSync();
      lease.database
        ..execute('VACUUM')
        ..execute('PRAGMA wal_checkpoint(TRUNCATE)');
      final afterVacuum = appFile().lengthSync();

      // Assert
      expect(pragma(lease: lease, name: 'auto_vacuum'), 0);
      expect(afterDelete, full);
      expect(afterVacuum, lessThan(full ~/ 10));
      expect(appFile().readAsBytesSync().sublist(0, 15), isNot(ascii.encode('SQLite format 3')));
    });
  });

  group('a file that cannot be read', () {
    test('a file of random bytes starts again empty with a new key', () async {
      // Arrange
      final random = Random(7);
      await support.create(recursive: true);
      appFile().writeAsBytesSync(Uint8List.fromList([for (var index = 0; index < 65536; index++) random.nextInt(256)]));
      folder.keys.key = DatabaseKey.generate();
      final before = folder.keys.key;

      // Act
      final lease = await openApp();

      // Assert
      expect(countRows(database: lease.database, table: 'notes_pages'), 0);
      expect(folder.keys.key, isNot(before));
    });

    test('a file of zeros starts again empty with a new key', () async {
      // Arrange
      await support.create(recursive: true);
      appFile().writeAsBytesSync(Uint8List(16384));
      folder.keys.key = DatabaseKey.generate();

      // Act
      final lease = await openApp();

      // Assert
      expect(countRows(database: lease.database, table: 'notes_pages'), 0);
    });

    test('starting again deletes only the file and its logs, never the '
        'other files of the folder', () async {
      // Arrange
      await support.create(recursive: true);
      appFile().writeAsStringSync('not a database at all');
      final neighbours = [
        File('${support.path}/${Database.fileName}.bak')..writeAsStringSync('a'),
        File('${support.path}/${Database.fileName}-other')..writeAsStringSync('b'),
        File('${support.path}/settings.json')..writeAsStringSync('c'),
      ];
      folder.keys.key = DatabaseKey.generate();

      // Act
      await openApp();

      // Assert
      for (final file in neighbours) {
        expect(file.existsSync(), isTrue, reason: file.path);
      }
    });

    test('a key store that loses its key between two launches starts a new '
        'file, and the old rows are gone for good', () async {
      // Arrange
      final first = await Database.open(module: notes(), keys: folder.keys);
      first.database.execute("INSERT INTO notes_pages VALUES ('old')");
      first.release();
      folder.keys.key = null;

      // Act
      final lease = await openApp();

      // Assert
      expect(countRows(database: lease.database, table: 'notes_pages'), 0);
      expect(folder.keys.key, isNotNull);
    });
  });
}
