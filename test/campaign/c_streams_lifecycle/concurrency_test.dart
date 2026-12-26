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
import 'dart:isolate';

import 'package:fiber_database/fiber_database.dart';
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/test_module.dart';

/// What another isolate needs to run [_InIsolate.statements] on a file in
/// one transaction, holding its write lock for [_InIsolate.hold].
final class _InIsolate {
  final String path;
  final DatabaseKey key;
  final SendPort ready;
  final List<String> statements;
  final Duration hold;

  const _InIsolate({
    required this.path,
    required this.key,
    required this.ready,
    required this.statements,
    required this.hold,
  });
}

/// Opens the file of [job], begins a transaction, runs its statements,
/// tells [_InIsolate.ready], waits [_InIsolate.hold], then commits.
Future<void> _runInIsolate(_InIsolate job) async {
  final keys = MemoryKeyStore()..key = job.key;
  final database = await openEncryptedDatabase(file: File(job.path), keys: keys);
  database.execute('BEGIN IMMEDIATE');
  job.statements.forEach(database.execute);
  job.ready.send(null);
  sleep(job.hold);
  database
    ..execute('COMMIT')
    ..close();
}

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

  /// Runs [statements] in another isolate that holds the write lock of the
  /// file for [hold], and completes once the isolate holds it; the second
  /// future completes when the isolate exits.
  Future<Future<void>> inOtherIsolate({
    required List<String> statements,
    Duration hold = const Duration(milliseconds: 400),
  }) async {
    final ready = ReceivePort();
    final exited = ReceivePort();
    await Isolate.spawn(
      _runInIsolate,
      _InIsolate(
        path: folder.file.path,
        key: folder.keys.key!,
        ready: ready.sendPort,
        statements: statements,
        hold: hold,
      ),
      onExit: exited.sendPort,
    );
    await ready.first;
    return exited.first;
  }

  test('a module migrated by another isolate while this one waits for the '
      'lock is not migrated twice', () async {
    // Arrange
    await leases.open(
      module: TestModule(name: 'keep', migrations: const []),
      database: await folder.open(),
    );
    final step = CountedMigration('CREATE TABLE race_rows (id INTEGER)');
    final race = TestModule(name: 'race', migrations: [step.step]);
    final exited = await inOtherIsolate(
      statements: ['CREATE TABLE race_rows (id INTEGER)', "INSERT INTO app_database_modules VALUES ('race', 1)"],
    );

    // Act
    final lease = leases.track(Database.lease(race));
    await exited;

    // Assert
    expect(step.runs, 0);
    expect(Database.versionOf(ModuleName('race')), 1);
    expect(lease.isReleased, isFalse);
  });

  test('a module migrated further by another isolate meanwhile is refused '
      'as a downgrade inside the migration', () async {
    // Arrange
    await leases.open(
      module: TestModule(name: 'keep', migrations: const []),
      database: await folder.open(),
    );
    final race = TestModule(name: 'race', migrations: [CountedMigration('CREATE TABLE race_a (id INTEGER)').step]);
    final exited = await inOtherIsolate(statements: ["INSERT INTO app_database_modules VALUES ('race', 2)"]);

    // Act
    Object? error;
    try {
      Database.lease(race);
    } on Object catch (caught) {
      error = caught;
    }
    await exited;

    // Assert
    expect(error, isA<DatabaseMigrationError>().having((error) => error.cause, 'cause', isA<DatabaseDowngradeError>()));
    expect(Database.versionOf(ModuleName('race')), 2);
  });

  test('a transaction of the typed tables waits for the write of another '
      'isolate, then commits', () async {
    // Arrange
    final notes = NotesTables();
    await notes.initialize(database: await folder.open());
    leases.track(notes.lease);
    final exited = await inOtherIsolate(
      statements: ["INSERT INTO notes_notes (text, priority) VALUES ('other', 'low')"],
    );
    final stopwatch = Stopwatch()..start();

    // Act
    notes.transaction(() => notes.notes.insert(const NoteDraft(text: 'this')));
    stopwatch.stop();
    await exited;

    // Assert
    expect(stopwatch.elapsed, greaterThan(const Duration(milliseconds: 200)));
    expect(notes.notes.all.count(), 2);
  });

  test('a write of another isolate held past the busy timeout makes the '
      'write here throw, and the rows stay as they were', () async {
    // Arrange
    final notes = NotesTables();
    await notes.initialize(database: await folder.open());
    leases.track(notes.lease);
    final exited = await inOtherIsolate(
      statements: ["INSERT INTO notes_notes (text, priority) VALUES ('other', 'low')"],
      hold: const Duration(milliseconds: 4500),
    );
    final stopwatch = Stopwatch()..start();

    // Act
    Object? error;
    try {
      notes.notes.insert(const NoteDraft(text: 'this'));
    } on Object catch (caught) {
      error = caught;
    }
    stopwatch.stop();
    await exited;

    // Assert
    expect(error, isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_BUSY));
    expect(stopwatch.elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 2500)));
    expect(notes.notes.all.get().single.text, 'other');
  });

  test('a migration that waits past the busy timeout throws, runs no step '
      'and keeps the foreign keys on', () async {
    // Arrange
    final keep = await leases.open(
      module: TestModule(name: 'keep', migrations: const []),
      database: await folder.open(),
    );
    final step = CountedMigration('CREATE TABLE late_rows (id INTEGER)');
    final late = TestModule(name: 'late', migrations: [step.step]);
    final exited = await inOtherIsolate(
      statements: ["INSERT INTO app_database_modules VALUES ('other', 1)"],
      hold: const Duration(milliseconds: 4500),
    );

    // Act
    Object? error;
    try {
      Database.lease(late);
    } on Object catch (caught) {
      error = caught;
    }
    final foreignKeys = keep.database.select('PRAGMA foreign_keys').single;
    await exited;

    // Assert
    expect(error, isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_BUSY));
    expect(step.runs, 0);
    expect(foreignKeys.values.single, 1);
    expect(Database.versionOf(ModuleName('late')), 0);
  });

  test('a stream does not see the rows of another isolate until a write '
      'here makes it read again', () async {
    // Arrange
    final notes = NotesTables();
    await notes.initialize(database: await folder.open());
    leases.track(notes.lease);
    final sizes = <int>[];
    final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
    await pumpEventQueue();
    final exited = await inOtherIsolate(
      statements: ["INSERT INTO notes_notes (text, priority) VALUES ('other', 'low')"],
      hold: Duration.zero,
    );
    await exited;
    await pumpEventQueue();
    final beforeOwnWrite = [...sizes];

    // Act
    notes.notes.insert(const NoteDraft(text: 'this'));
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(beforeOwnWrite, [0]);
    expect(sizes, [0, 2]);
  });

  test('a second connection to the file, as after a hot restart, reads '
      'the rows of the first and writes beside it', () async {
    // Arrange
    final notes = NotesTables();
    await notes.initialize(database: await folder.open());
    leases.track(notes.lease);
    final leaked = await folder.open();
    addTearDown(leaked.close);

    // Act
    leaked.execute("INSERT INTO notes_notes (text, priority) VALUES ('old run', 'low')");
    notes.notes.insert(const NoteDraft(text: 'new run'));

    // Assert
    expect(notes.notes.all.count(), 2);
    expect(countRows(database: leaked, table: 'notes_notes'), 2);
  });

  test('the connection is in write-ahead log mode with foreign keys on', () async {
    // Arrange
    final lease = await leases.open(
      module: TestModule(name: 'keep', migrations: const []),
      database: await folder.open(),
    );

    // Act
    final mode = lease.database.select('PRAGMA journal_mode').single;
    final keys = lease.database.select('PRAGMA foreign_keys').single;

    // Assert
    expect(mode.values.single, 'wal');
    expect(keys.values.single, 1);
  });

  group('a disk that refuses the write', () {
    test('a typed insert on a full disk throws, keeps nothing, and a stream '
        'reads nothing', () async {
      // Arrange
      final notes = NotesTables();
      await notes.initialize(database: await folder.open());
      leases.track(notes.lease);
      var reads = 0;
      final subscription = notes.notes.all.stream().listen((_) => reads++);
      await pumpEventQueue();
      final pages = notes.database.select('PRAGMA page_count').single;
      notes.database.execute('PRAGMA max_page_count = ${pages.values.single}');

      // Act
      void fill() => notes.transaction(() {
        for (var index = 0; index < 1000; index++) {
          notes.notes.insert(NoteDraft(text: 'x' * 1000));
        }
      });

      // Assert
      expect(
        fill,
        throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_FULL)),
      );
      await pumpEventQueue();
      await subscription.cancel();
      expect(reads, 1);
      expect(notes.notes.all.count(), 0);
      expect(notes.database.autocommit, isTrue);
    });

    test('a typed write on a read-only file throws, and reads still work', () async {
      // Arrange
      final first = NotesTables();
      await first.initialize(database: await folder.open());
      first.notes.insert(const NoteDraft(text: 'kept'));
      first.database.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      await first.dispose();
      await Process.run('chmod', ['444', folder.file.path]);
      final notes = NotesTables();
      await notes.initialize(
        database: sqlite3.open(folder.file.path, mode: OpenMode.readOnly)
          ..execute("PRAGMA cipher = 'chacha20'")
          ..execute('PRAGMA kdf_iter = 1')
          ..execute("PRAGMA hexkey = '${folder.keys.key!.hex}'"),
      );
      leases.track(notes.lease);

      // Act
      void write() => notes.notes.insert(const NoteDraft(text: 'refused'));

      // Assert
      expect(
        write,
        throwsA(isA<SqliteException>().having((error) => error.resultCode, 'resultCode', SqlError.SQLITE_READONLY)),
      );
      expect(notes.notes.all.get().single.text, 'kept');
    });
  });
}
