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

import 'package:meta/meta.dart';

/// Why the database started over with an empty file.
enum DatabaseRecoveryReason {
  /// The key store had no key for a file that exists: the app was restored
  /// on another device, the user cleared the secure storage, or the system
  /// lost the key.
  keyLost,

  /// The key was there but the file could not be read with it: the file is
  /// damaged, or was written with another key.
  unreadable,
}

/// What happened when the database could not read its file and started
/// over with an empty one.
///
/// The old file is never deleted: it is moved aside, next to the new one,
/// as `app.sqlite.unreadable-<time>` with its `-wal` and `-shm`, and the
/// two most recent are kept. `Database.recovery` gives this to the app, so
/// it can tell the user, log it, or send it to its telemetry:
///
/// ```dart
/// Database.recovery.stream.listen((recovery) {
///   if (recovery == null) return;
///   analytics.log('database_reset', {'reason': recovery.reason.name});
///   showSnackBar('Your local data could not be read and was reset.');
/// });
/// ```
@immutable
final class DatabaseRecovery {
  /// Why the file could not be read.
  final DatabaseRecoveryReason reason;

  /// The path of the database file that could not be read, where the new
  /// empty database now is.
  final String path;

  /// The path the unreadable file was moved to.
  final String quarantined;

  /// When it was moved aside.
  final DateTime at;

  /// The recovery of the file at [path], moved to [quarantined] at [at] for
  /// [reason].
  const DatabaseRecovery({required this.reason, required this.path, required this.quarantined, required this.at});

  @override
  bool operator ==(Object other) =>
      other is DatabaseRecovery &&
      other.reason == reason &&
      other.path == path &&
      other.quarantined == quarantined &&
      other.at == at;

  @override
  int get hashCode => Object.hash(reason, path, quarantined, at);

  @override
  String toString() =>
      'DatabaseRecovery(${reason.name}: the unreadable file $path was moved to '
      '$quarantined at ${at.toIso8601String()})';
}
