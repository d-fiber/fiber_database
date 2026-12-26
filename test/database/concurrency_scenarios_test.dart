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

import '../support/scenario_support.dart';
import '../support/test_module.dart';

/// What another isolate needs to hold the write lock of a file for a while.
final class _LockHolder {
  final String path;
  final DatabaseKey key;
  final SendPort ready;
  final Duration hold;

  const _LockHolder({required this.path, required this.key, required this.ready, required this.hold});
}

/// Opens the file of [holder] in this isolate, takes its write lock, tells
/// [_LockHolder.ready], holds the lock for [_LockHolder.hold], then commits.
Future<void> _holdWriteLock(_LockHolder holder) async {
  final keys = MemoryKeyStore()..key = holder.key;
  final database = await openEncryptedDatabase(file: File(holder.path), keys: keys);
  database
    ..execute('BEGIN IMMEDIATE')
    ..execute("INSERT INTO notes_pages VALUES ('other isolate')");
  holder.ready.send(null);
  sleep(holder.hold);
  database
    ..execute('COMMIT')
    ..close();
}

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;
  late DatabaseLease lease;

  setUp(() async {
    leases = LeaseTracker();
    folder = DatabaseFolder();
    lease = await leases.open(
      module: TestModule(
        name: 'notes',
        migrations: const [
          DatabaseMigration.sql(['CREATE TABLE notes_pages (text TEXT)']),
        ],
      ),
      database: await folder.open(),
    );
  });

  tearDown(() {
    leases.release();
    folder.delete();
  });

  Future<Isolate> lockFromOtherIsolate(Duration hold) async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(
      _holdWriteLock,
      _LockHolder(path: folder.file.path, key: folder.keys.key!, ready: ready.sendPort, hold: hold),
    );
    await ready.first;
    return isolate;
  }

  test('a write waits for the write of another isolate', () async {
    // Arrange
    final exited = ReceivePort();
    final isolate = await lockFromOtherIsolate(const Duration(milliseconds: 400));
    isolate.addOnExitListener(exited.sendPort);
    final stopwatch = Stopwatch()..start();

    // Act
    lease.database.execute("INSERT INTO notes_pages VALUES ('this isolate')");
    stopwatch.stop();
    await exited.first;

    // Assert
    expect(stopwatch.elapsed, greaterThan(const Duration(milliseconds: 200)));
    expect(countRows(database: lease.database, table: 'notes_pages'), 2);
  });

  test('a read never waits for the write of another isolate', () async {
    // Arrange
    final exited = ReceivePort();
    final isolate = await lockFromOtherIsolate(const Duration(milliseconds: 400));
    isolate.addOnExitListener(exited.sendPort);
    final stopwatch = Stopwatch()..start();

    // Act
    final rows = countRows(database: lease.database, table: 'notes_pages');
    stopwatch.stop();
    await exited.first;

    // Assert
    expect(rows, 0);
    expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 200)));
  });

  test('the file is in write-ahead log mode', () {
    // Arrange
    final database = lease.database;

    // Act
    final mode = database.select('PRAGMA journal_mode').single.values.single;

    // Assert
    expect(mode, 'wal');
  });
}
