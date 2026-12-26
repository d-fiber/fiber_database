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
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' hide Database;

/// What another isolate needs to hold the lock of a file for a while.
final class _LockHolder {
  final String path;
  final SendPort ready;
  final Duration hold;

  const _LockHolder({required this.path, required this.ready, required this.hold});
}

/// Opens the file of [holder], takes its exclusive lock, tells
/// [_LockHolder.ready], holds the lock for [_LockHolder.hold], then commits.
void _holdExclusiveLock(_LockHolder holder) {
  final database = sqlite3.open(holder.path)
    ..execute('BEGIN EXCLUSIVE')
    ..execute("INSERT INTO pages VALUES ('other isolate')");
  holder.ready.send(null);
  sleep(holder.hold);
  database
    ..execute('COMMIT')
    ..close();
}

void main() {
  late Directory folder;
  late String path;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('database_lock_wait');
    path = '${folder.path}/app.sqlite';
    sqlite3.open(path)
      ..execute('CREATE TABLE pages (text TEXT)')
      ..close();
  });

  tearDown(() {
    Database.reset();
    folder.deleteSync(recursive: true);
  });

  test('opening waits for the lock another connection holds on the file', () async {
    // Arrange
    final ready = ReceivePort();
    final exited = ReceivePort();
    final isolate = await Isolate.spawn(
      _holdExclusiveLock,
      _LockHolder(path: path, ready: ready.sendPort, hold: const Duration(milliseconds: 400)),
    );
    isolate.addOnExitListener(exited.sendPort);
    await ready.first;
    final stopwatch = Stopwatch()..start();

    // Act
    await Database.initialize(database: sqlite3.open(path), keys: MemoryKeyStore());
    stopwatch.stop();
    await exited.first;

    // Assert
    expect(stopwatch.elapsed, greaterThan(const Duration(milliseconds: 200)));
    expect(Database.isInitialized.value, isTrue);
  });
}
