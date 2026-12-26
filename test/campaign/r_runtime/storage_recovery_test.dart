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

import 'package:fiber_database/fiber_database.dart';
import 'package:fiber_database/src/database/open/backup_exclusion.dart';
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:fiber_database/src/database/open/open_database_native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart' as native;

import '../../support/scenario_support.dart';
import '../../support/test_module.dart';

/// A key store that finds no key for its first [misses] reads, as a
/// Keystore that answers empty for a moment after a boot.
final class _LateKeyStore implements DatabaseKeyStore {
  final MemoryKeyStore _inner;
  int misses;

  _LateKeyStore({required this._inner, required this.misses});

  @override
  Future<DatabaseKey?> get() async {
    if (misses > 0) {
      misses--;
      return null;
    }
    return _inner.get();
  }

  @override
  Future<void> save(DatabaseKey key) => _inner.save(key);

  @override
  Future<void> delete() => _inner.delete();

  @override
  DatabaseKeyStore named(KeyName name) => _inner.named(name);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DatabaseFolder folder;

  setUp(() => folder = DatabaseFolder('runtime_storage'));

  tearDown(() => folder.delete());

  Future<void> writeSecret() => folder.write(
    (database) => database
      ..execute('CREATE TABLE notes (text TEXT)')
      ..execute("INSERT INTO notes VALUES ('kept')"),
  );

  Future<native.Database> openQuick({DatabaseKeyStore? keys, void Function(DatabaseRecovery recovery)? onRecovery}) =>
      openEncryptedDatabase(
        file: folder.file,
        keys: keys ?? folder.keys,
        onRecovery: onRecovery,
        retryDelays: const [Duration.zero, Duration.zero],
      );

  List<String> aside() =>
      folder.directory
          .listSync()
          .map((entity) => entity.uri.pathSegments.last)
          .toList()
          .where((name) => name.contains('.unreadable-'))
          .toList()
        ..sort();

  bool readsWith({required String path, required DatabaseKey key}) {
    final database = native.sqlite3.open(path);
    try {
      database
        ..execute("PRAGMA cipher = 'chacha20'")
        ..execute('PRAGMA kdf_iter = 1')
        ..execute("PRAGMA hexkey = '${key.hex}'")
        ..select('SELECT count(*) FROM sqlite_master');
      return true;
    } on native.SqliteException {
      return false;
    } finally {
      database.close();
    }
  }

  group('a lost or unreadable key', () {
    test('moves the file aside, never deletes it, and starts empty', () async {
      // Arrange
      await writeSecret();
      final lost = folder.keys.key!;
      folder.keys.key = null;
      final recoveries = <DatabaseRecovery>[];

      // Act
      final database = await openQuick(onRecovery: recoveries.add);
      addTearDown(database.close);

      // Assert
      expect(recoveries, hasLength(1));
      final recovery = recoveries.single;
      expect(recovery.reason, DatabaseRecoveryReason.keyLost);
      expect(recovery.quarantined, startsWith('${folder.file.path}.unreadable-'));
      expect(File(recovery.quarantined).existsSync(), isTrue);
      expect(readsWith(path: recovery.quarantined, key: lost), isTrue);
      expect(hasTable(database: database, name: 'notes'), isFalse);
      expect(folder.keys.key, isNot(lost));
    });

    test('names the reason when the key is there but does not read the file', () async {
      // Arrange
      await writeSecret();
      folder.keys.key = DatabaseKey.generate();
      final recoveries = <DatabaseRecovery>[];

      // Act
      final database = await openQuick(onRecovery: recoveries.add);
      addTearDown(database.close);

      // Assert
      expect(recoveries.single.reason, DatabaseRecoveryReason.unreadable);
    });

    test('takes the log of the file along', () async {
      // Arrange
      await writeSecret();
      File('${folder.file.path}-wal').writeAsBytesSync([1, 2, 3]);
      folder.keys.key = null;
      DatabaseRecovery? recovery;

      // Act
      final database = await openQuick(onRecovery: (value) => recovery = value);
      addTearDown(database.close);

      // Assert
      expect(File('${recovery!.quarantined}-wal').readAsBytesSync(), [1, 2, 3]);
    });

    test('keeps the two most recent files aside', () async {
      // Arrange
      for (var round = 0; round < 3; round++) {
        await writeSecret();
        folder.keys.key = null;
        (await openQuick()).close();
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final before = aside();

      // Act
      folder.keys.key = null;
      (await openQuick()).close();

      // Assert
      final after = aside();
      expect(after, hasLength(2));
      expect(after, isNot(contains(before.first)));
    });

    test('reads the key again when the store fails for a moment, and keeps '
        'the data', () async {
      // Arrange
      await writeSecret();
      folder.keys.failingReads = 2;
      final readsBefore = folder.keys.reads;
      final recoveries = <DatabaseRecovery>[];

      // Act
      final database = await openQuick(onRecovery: recoveries.add);
      addTearDown(database.close);

      // Assert
      expect(folder.keys.reads - readsBefore, 3);
      expect(recoveries, isEmpty);
      expect(countRows(database: database, table: 'notes'), 1);
      expect(aside(), isEmpty);
    });

    test('reads the key again when the store answers empty for a moment', () async {
      // Arrange
      await writeSecret();
      final late = _LateKeyStore(inner: folder.keys, misses: 2);

      // Act
      final database = await openQuick(keys: late);
      addTearDown(database.close);

      // Assert
      expect(countRows(database: database, table: 'notes'), 1);
      expect(aside(), isEmpty);
    });

    test('leaves the file as it is when the store keeps failing, so that a '
        'later open reads it', () async {
      // Arrange
      await writeSecret();
      folder.keys.failingReads = 99;

      // Act
      final opening = openQuick();

      // Assert
      await expectLater(opening, throwsA(isA<DatabaseKeyUnavailableError>()));
      expect(aside(), isEmpty);
      folder.keys.failingReads = 0;
      final database = await openQuick();
      addTearDown(database.close);
      expect(countRows(database: database, table: 'notes'), 1);
    });

    test('of a new install starts at once, without reading again', () async {
      // Arrange
      final readsBefore = folder.keys.reads;

      // Act
      final database = await openQuick();
      addTearDown(database.close);

      // Assert
      expect(folder.keys.reads - readsBefore, 1);
      expect(aside(), isEmpty);
    });
  });

  group('Database.recovery', () {
    const channel = MethodChannel('plugins.flutter.io/path_provider');

    setUp(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'getApplicationSupportDirectory' ? folder.directory.path : null,
      ),
    );

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );

    TestModule notes() => TestModule(
      name: 'notes',
      migrations: const [
        DatabaseMigration.sql(['CREATE TABLE notes_pages (text TEXT) STRICT']),
      ],
    );

    test('tells the app the file was moved aside', () async {
      // Arrange
      await writeSecret();
      folder.keys.key = null;
      final seen = <DatabaseRecovery?>[];
      final subscription = Database.recovery.stream.listen(seen.add);

      // Act
      final lease = await Database.open(module: notes(), keys: folder.keys);
      lease.release();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(Database.recovery.value?.reason, DatabaseRecoveryReason.keyLost);
      expect(seen.last, Database.recovery.value);
      expect(aside(), isNotEmpty);
    });

    test('gives the app the file read, the file moved aside and the time, as a typed value', () async {
      // Arrange
      await writeSecret();
      folder.keys.key = null;
      final before = DateTime.now().toUtc();

      // Act
      final lease = await Database.open(module: notes(), keys: folder.keys);
      lease.release();
      final recovery = Database.recovery.value!;

      // Assert
      expect(recovery.path, folder.file.path);
      expect(recovery.quarantined, startsWith('${folder.file.path}.unreadable-'));
      expect(File(recovery.quarantined).existsSync(), isTrue);
      expect(recovery.at.isBefore(before), isFalse);
      expect(recovery.at.isUtc, isTrue);
    });

    test('marks the file out of the backups of macOS and iOS, unless the app '
        'opts out', () async {
      // Arrange
      final first = await Database.open(module: notes(), keys: folder.keys);
      first.release();
      final isExcluded = isExcludedFromBackup(folder.file.path);

      // Act
      final second = await Database.open(module: notes(), keys: folder.keys, isExcludedFromBackup: false);
      second.release();

      // Assert
      if (Platform.isMacOS || Platform.isIOS) {
        expect(isExcluded, isTrue);
        expect(isExcludedFromBackup(folder.file.path), isFalse);
      } else {
        expect(isExcluded, isNull);
      }
    });
  });

  group('the Android folder', () {
    late Directory files;

    setUp(() => files = Directory('${folder.directory.path}/files')..createSync());

    test('is no_backup, and a file of an older version moves there with its '
        'log', () async {
      // Arrange
      File('${files.path}/app.sqlite').writeAsStringSync('main');
      File('${files.path}/app.sqlite-wal').writeAsStringSync('log');

      // Act
      final target = await androidFolder(support: files, name: 'app.sqlite', isExcludedFromBackup: true);

      // Assert
      expect(target.path, '${folder.directory.path}/no_backup');
      expect(File('${target.path}/app.sqlite').readAsStringSync(), 'main');
      expect(File('${target.path}/app.sqlite-wal').readAsStringSync(), 'log');
      expect(File('${files.path}/app.sqlite').existsSync(), isFalse);
    });

    test('is the files folder when the app opts out, the file moving back', () async {
      // Arrange
      final noBackup = Directory('${folder.directory.path}/no_backup')..createSync();
      File('${noBackup.path}/app.sqlite').writeAsStringSync('main');

      // Act
      final target = await androidFolder(support: files, name: 'app.sqlite', isExcludedFromBackup: false);

      // Assert
      expect(target.path, files.path);
      expect(File('${files.path}/app.sqlite').readAsStringSync(), 'main');
    });

    test('never overwrites a database already in place', () async {
      // Arrange
      final noBackup = Directory('${folder.directory.path}/no_backup')..createSync();
      File('${noBackup.path}/app.sqlite').writeAsStringSync('new');
      File('${files.path}/app.sqlite').writeAsStringSync('old');

      // Act
      await androidFolder(support: files, name: 'app.sqlite', isExcludedFromBackup: true);

      // Assert
      expect(File('${noBackup.path}/app.sqlite').readAsStringSync(), 'new');
      expect(File('${files.path}/app.sqlite').readAsStringSync(), 'old');
    });
  });

  group('Database.rotateKey', () {
    TestModule notes() => TestModule(
      name: 'notes',
      migrations: const [
        DatabaseMigration.sql(['CREATE TABLE notes_pages (text TEXT) STRICT']),
      ],
    );

    test('encrypts the file with the new key: it reads with it, and no '
        'longer with the old one', () async {
      // Arrange
      final lease = await Database.open(module: notes(), database: await folder.open(), keys: folder.keys);
      lease.database.execute("INSERT INTO notes_pages VALUES ('secret')");
      final old = folder.keys.key!;
      final key = DatabaseKey.generate();

      // Act
      await Database.rotateKey(key);
      lease.database.execute("INSERT INTO notes_pages VALUES ('after')");
      lease.release();

      // Assert
      expect(folder.keys.key, key);
      expect(folder.keys.named(KeyName.nextDatabase).key, isNull);
      expect(readsWith(path: folder.file.path, key: old), isFalse);
      expect(readsWith(path: folder.file.path, key: key), isTrue);
      final reopened = await folder.open();
      addTearDown(reopened.close);
      expect(countRows(database: reopened, table: 'notes_pages'), 2);
      expect(reopened.select('PRAGMA journal_mode').single[0].toString(), 'wal');
    });

    test('stopped after the file changed, before the key was stored, opens '
        'with the key kept aside', () async {
      // Arrange
      await writeSecret();
      final key = DatabaseKey.generate();
      folder.keys.named(KeyName.nextDatabase).key = key;
      final database = await folder.open();
      database
        ..execute('PRAGMA journal_mode = DELETE')
        ..execute("PRAGMA hexrekey = '${key.hex}'")
        ..close();

      // Act
      final reopened = await openQuick();
      addTearDown(reopened.close);

      // Assert
      expect(countRows(database: reopened, table: 'notes'), 1);
      expect(folder.keys.key, key);
      expect(folder.keys.named(KeyName.nextDatabase).key, isNull);
      expect(aside(), isEmpty);
    });

    test('is refused inside a transaction, and changes nothing', () async {
      // Arrange
      final lease = await Database.open(module: notes(), database: await folder.open(), keys: folder.keys);
      addTearDown(lease.release);
      final old = folder.keys.key;
      lease.database.execute('BEGIN');
      addTearDown(() => lease.database.execute('ROLLBACK'));

      // Act
      final rotation = Database.rotateKey(DatabaseKey.generate());

      // Assert
      await expectLater(rotation, throwsA(isA<DatabaseBusyError>()));
      expect(folder.keys.key, old);
    });

    test('needs the database open', () async {
      // Act
      final rotation = Database.rotateKey(DatabaseKey.generate());

      // Assert
      await expectLater(rotation, throwsA(isA<NotInitializedError>()));
    });
  });

  group('the free pages', () {
    TestModule pages() => TestModule(
      name: 'pages',
      migrations: const [
        DatabaseMigration.sql(['CREATE TABLE pages_rows (text TEXT) STRICT']),
      ],
    );

    void fill({required CommonDatabase database, String table = 'pages_rows'}) {
      database.execute('BEGIN');
      for (var index = 0; index < 4000; index++) {
        database.execute('INSERT INTO $table VALUES (?)', ['row ' * 400]);
      }
      database.execute('COMMIT');
    }

    int pragma({required CommonDatabase database, required String name}) =>
        database.select('PRAGMA $name').single[0] as int;

    test('stay off auto vacuum, which damages a file of this cipher when an '
        'index is dropped', () async {
      // Arrange
      final database = await folder.open();
      addTearDown(database.close);

      // Act
      database
        ..execute('BEGIN IMMEDIATE')
        ..execute(
          'CREATE TABLE a_rows (id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'body TEXT)',
        )
        ..execute('CREATE INDEX a_rows_body ON a_rows (body)')
        ..execute('CREATE TABLE b_rows (a_id INTEGER REFERENCES a_rows (id))')
        ..execute('DROP INDEX a_rows_body')
        ..execute('COMMIT');

      // Assert
      expect(pragma(database: database, name: 'auto_vacuum'), 0);
      expect(database.select('PRAGMA integrity_check').single[0], 'ok');
    });

    test('Database.compact gives back the space of a large delete, still '
        'encrypted', () async {
      // Arrange
      final lease = await Database.open(module: pages(), database: await folder.open(), keys: folder.keys);
      addTearDown(lease.release);
      fill(database: lease.database);
      lease.database.execute('DELETE FROM pages_rows');
      final stopwatch = Stopwatch()..start();

      // Act
      final freed = Database.compact();

      // Assert
      stdout.writeln(
        'compact: ${freed ~/ 1024} KiB freed in '
        '${stopwatch.elapsedMilliseconds} ms',
      );
      expect(freed, greaterThan(1024 * 1024));
      expect(pragma(database: lease.database, name: 'freelist_count'), 0);
      expect(folder.bytes.sublist(0, 6), isNot('SQLite'.codeUnits));
    });

    test('Database.compact is refused inside a transaction', () async {
      // Arrange
      final lease = await Database.open(module: pages(), database: await folder.open(), keys: folder.keys);
      addTearDown(lease.release);
      lease.database.execute('BEGIN');
      addTearDown(() => lease.database.execute('ROLLBACK'));

      // Act
      int compact() => Database.compact();

      // Assert
      expect(compact, throwsA(isA<DatabaseBusyError>()));
    });
  });
}
