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

import 'package:fiber_database/src/database/key/database_key_store.dart';
import 'package:fiber_database/src/database/recovery/database_recovery.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/wasm.dart';

/// The SQLite of the page and its file system, loaded once: a database
/// opened again after its last lease reads the same blocks, the writes the
/// browser has not stored yet included.
Future<WasmSqlite3>? _sqlite;

/// Opens the database [name] in the browser storage of the site; the app
/// serves `sqlite3.wasm` next to its `index.html`.
///
/// It is not encrypted and [keys] is not read: the key would sit in the
/// same browser as the data, so it would protect nothing. A browser has no
/// backup to leave it out of, and never recovers a file, so
/// [isExcludedFromBackup], [isRecoveryAllowed] and [onRecovery] are not
/// used.
@internal
Future<CommonDatabase> openDatabase({
  required String name,
  required DatabaseKeyStore keys,
  bool isExcludedFromBackup = true,
  bool isRecoveryAllowed = true,
  Duration lockTimeout = Duration.zero,
  void Function(DatabaseRecovery recovery)? onRecovery,
}) async {
  final loading = _sqlite ??= _load();
  try {
    return (await loading).open('/$name');
  } on Object {
    if (identical(_sqlite, loading)) _sqlite = null;
    rethrow;
  }
}

Future<WasmSqlite3> _load() async {
  final sqlite = await WasmSqlite3.loadFromUrlString('sqlite3.wasm');
  final fileSystem = await IndexedDbFileSystem.open(dbName: 'app_database');
  sqlite.registerVirtualFileSystem(fileSystem, makeDefault: true);
  return sqlite;
}

/// Makes a write on [database] wait up to [timeout] for the lock of another
/// connection, such as another tab of the site.
@internal
void waitForLocks({required CommonDatabase database, required Duration timeout}) =>
    database.execute('PRAGMA busy_timeout = ${timeout.inMilliseconds}');
