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

import 'dart:developer' as developer;
import 'dart:io';

import 'package:fiber_database/src/database/key/database_key.dart';
import 'package:fiber_database/src/database/key/database_key_store.dart';
import 'package:fiber_database/src/database/key/key_name.dart';
import 'package:fiber_database/src/database/open/lock_wait.dart';
import 'package:fiber_database/src/database/recovery/database_recovery.dart';
import 'package:fiber_database/src/database/recovery/database_unreadable_exception.dart';
import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/sqlite3.dart';

/// How long to wait before each new read of a key store that failed, or
/// that found no key for a file that exists: the Android Keystore and the
/// Keychain right after boot fail now and then and answer a moment later.
const List<Duration> keyRetryDelays = [Duration(milliseconds: 50), Duration(milliseconds: 250), Duration(seconds: 1)];

/// How many unreadable files are kept aside, the most recent ones.
const int keptUnreadable = 2;

/// Opens [file] encrypted with the key of [keys], so a copy of the file is
/// unreadable without the key.
///
/// A key store that fails is read again after each of [retryDelays], and
/// throws a [DatabaseKeyUnavailableError] if it still fails: the file is
/// left as it is, and a later open tries again. When the key is lost, or
/// the file cannot be read with it, the file is never deleted: it is moved
/// aside as `<name>.unreadable-<time>`, a new file starts with a new key,
/// and [onRecovery] is told. Unless [isRecoveryAllowed]: then it throws a
/// [DatabaseUnreadableException], and the file and the key store stay as
/// they are.
///
/// Throws a [DatabaseNotEncryptedError] when the app cannot encrypt.
@internal
Future<Database> openEncryptedDatabase({
  required File file,
  required DatabaseKeyStore keys,
  bool isRecoveryAllowed = true,
  Duration lockTimeout = Duration.zero,
  void Function(DatabaseRecovery recovery)? onRecovery,
  List<Duration> retryDelays = keyRetryDelays,
}) async {
  final isExisting = file.existsSync() && file.lengthSync() > 0;
  var kept = await _read(keys: keys, retryDelays: retryDelays);
  for (final delay in isExisting ? retryDelays : const <Duration>[]) {
    if (kept != null) break;
    await Future<void>.delayed(delay);
    kept = await _read(keys: keys, retryDelays: const []);
  }
  if (kept != null) {
    final database = _tryOpen(file: file, key: kept, lockTimeout: lockTimeout);
    if (database != null) return database;
  }
  final next = keys.named(KeyName.nextDatabase);
  if (isExisting) {
    final pending = await _read(keys: next, retryDelays: retryDelays);
    if (pending != null) {
      final database = _tryOpen(file: file, key: pending, lockTimeout: lockTimeout);
      if (database != null) {
        await _write(keys: keys, key: pending);
        await _delete(next);
        return database;
      }
    }
  }
  final reason = kept == null ? DatabaseRecoveryReason.keyLost : DatabaseRecoveryReason.unreadable;
  if (isExisting && !isRecoveryAllowed) {
    throw DatabaseUnreadableException(reason: reason, path: file.path);
  }
  final recovery = isExisting ? _quarantine(file: file, reason: reason) : null;
  final key = DatabaseKey.generate();
  await _write(keys: keys, key: key);
  final database =
      _tryOpen(file: file, key: key, lockTimeout: lockTimeout) ??
      (throw StateError('A new database refused its own key.'));
  if (recovery != null) {
    developer.log(
      'The database could not be read (${recovery.reason.name}) and starts '
      'over empty; the old file is kept at ${recovery.quarantined}.',
      name: 'fiber_database',
      level: 900,
    );
    onRecovery?.call(recovery);
  }
  return database;
}

/// [file] opened with [key], `null` when it cannot be read with it. The
/// connection waits up to [lockTimeout] for the lock of another one from
/// its first statement, since reading the key reads the file.
Database? _tryOpen({required File file, required DatabaseKey key, required Duration lockTimeout}) {
  final database = sqlite3.open(file.path);
  waitForLocks(database: database, timeout: lockTimeout);
  try {
    if (database.select('PRAGMA cipher').isEmpty) {
      throw DatabaseNotEncryptedError();
    }
    database
      ..execute("PRAGMA cipher = 'chacha20'")
      ..execute('PRAGMA kdf_iter = 1')
      ..execute("PRAGMA hexkey = '${key.hex}'")
      ..execute('PRAGMA journal_mode = WAL')
      ..execute('PRAGMA temp_store = MEMORY');
    return database;
  } on SqliteException catch (error) {
    database.close();
    if (_unreadable.contains(error.resultCode)) return null;
    rethrow;
  } on Object {
    database.close();
    rethrow;
  }
}

/// The errors of a file whose data cannot be read anymore.
const Set<int> _unreadable = {SqlError.SQLITE_NOTADB, SqlError.SQLITE_CORRUPT};

/// The suffixes of the files SQLite writes next to a database.
const List<String> _parts = ['', '-wal', '-shm', '-journal'];

/// Moves [file] and its parts aside, keeping the [keptUnreadable] most
/// recent files moved aside, and returns what it did.
DatabaseRecovery _quarantine({required File file, required DatabaseRecoveryReason reason}) {
  final at = DateTime.now().toUtc();
  final stamp = at.toIso8601String().replaceAll('-', '').replaceAll(':', '').replaceAll('.', '');
  var target = '${file.path}.unreadable-$stamp';
  for (var index = 2; File(target).existsSync(); index++) {
    target = '${file.path}.unreadable-$stamp-$index';
  }
  for (final suffix in _parts) {
    final part = File('${file.path}$suffix');
    if (part.existsSync()) {
      part.renameSync('$target$suffix');
    }
  }
  _keepRecent(file);
  return DatabaseRecovery(reason: reason, quarantined: target, at: at);
}

/// Deletes the files moved aside beyond the [keptUnreadable] most recent.
void _keepRecent(File file) {
  final prefix = '${file.uri.pathSegments.last}.unreadable-';
  final aside = <File>[];
  for (final entity in file.parent.listSync()) {
    final name = entity.uri.pathSegments.last;
    if (entity is! File || !name.startsWith(prefix)) continue;
    if (_parts.skip(1).any(name.endsWith)) continue;
    aside.add(entity);
  }
  aside.sort((a, b) => b.path.compareTo(a.path));
  for (final old in aside.skip(keptUnreadable)) {
    for (final suffix in _parts) {
      final part = File('${old.path}$suffix');
      if (part.existsSync()) part.deleteSync();
    }
  }
}

/// The key of [keys], read again after each of [retryDelays] while the
/// store fails.
Future<DatabaseKey?> _read({required DatabaseKeyStore keys, required List<Duration> retryDelays}) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await keys.read();
    } on Object catch (error) {
      if (attempt >= retryDelays.length) {
        throw DatabaseKeyUnavailableError(error);
      }
      await Future<void>.delayed(retryDelays[attempt]);
    }
  }
}

Future<void> _write({required DatabaseKeyStore keys, required DatabaseKey key}) async {
  try {
    await keys.write(key);
  } on Object catch (error) {
    throw DatabaseKeyUnavailableError(error);
  }
}

Future<void> _delete(DatabaseKeyStore keys) async {
  try {
    await keys.delete();
  } on Object catch (error) {
    throw DatabaseKeyUnavailableError(error);
  }
}
