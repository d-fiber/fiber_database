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

import 'package:fiber_database/src/database/key/database_key_store.dart';
import 'package:fiber_database/src/database/open/backup_exclusion.dart';
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:fiber_database/src/database/recovery/database_recovery.dart';
import 'package:fiber_database/src/database/recovery/database_unreadable_exception.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';

export 'package:fiber_database/src/database/open/lock_wait.dart' show waitForLocks;

/// The suffixes of the files SQLite writes next to a database.
const List<String> _parts = ['', '-wal', '-shm', '-journal'];

/// Opens the file [name] in the app support folder, which the user does
/// not see and the system does not clear, encrypted with the key of
/// [keys].
///
/// When [isExcludedFromBackup], the file is left out of the backups: on
/// Android it lives in the folder the system never backs up, where a file
/// of an older version is moved; on iOS and macOS its files are marked
/// `isExcludedFromBackup`. The key stays on the device, so a backup of the
/// file could never be read on another one.
///
/// When not [isRecoveryAllowed], a file that cannot be read throws a
/// [DatabaseUnreadableException] instead of starting over.
///
/// From its first statement, the connection waits up to [lockTimeout] for
/// the lock of another connection to the file.
@internal
Future<CommonDatabase> openDatabase({
  required String name,
  required DatabaseKeyStore keys,
  bool isExcludedFromBackup = true,
  bool isRecoveryAllowed = true,
  Duration lockTimeout = Duration.zero,
  void Function(DatabaseRecovery recovery)? onRecovery,
}) async {
  final support = await getApplicationSupportDirectory();
  final folder = Platform.isAndroid
      ? await androidFolder(support: support, name: name, isExcludedFromBackup: isExcludedFromBackup)
      : support;
  await folder.create(recursive: true);
  final file = File(p.join(folder.path, name));
  final database = await openEncryptedDatabase(
    file: file,
    keys: keys,
    isRecoveryAllowed: isRecoveryAllowed,
    lockTimeout: lockTimeout,
    onRecovery: onRecovery,
  );
  markExcludedFromBackup(
    paths: _parts.map((suffix) => '${file.path}$suffix').toList(),
    isExcluded: isExcludedFromBackup,
  );
  return database;
}

/// The folder of the database on Android: `no_backup`, next to the
/// `files` folder of [support], when [isExcludedFromBackup], else [support].
///
/// The files of [name] found in the other folder, left there by an older
/// version or before a change of [isExcludedFromBackup], are moved first,
/// unless the folder already holds a database.
@internal
@visibleForTesting
Future<Directory> androidFolder({
  required Directory support,
  required String name,
  required bool isExcludedFromBackup,
}) async {
  final noBackup = Directory(p.join(support.parent.path, 'no_backup'));
  final target = isExcludedFromBackup ? noBackup : support;
  final source = isExcludedFromBackup ? support : noBackup;
  final from = File(p.join(source.path, name));
  final to = File(p.join(target.path, name));
  if (from.existsSync() && !to.existsSync()) {
    await target.create(recursive: true);
    for (final suffix in _parts.reversed) {
      final part = File('${from.path}$suffix');
      if (part.existsSync()) {
        part.renameSync('${to.path}$suffix');
      }
    }
  }
  return target;
}
