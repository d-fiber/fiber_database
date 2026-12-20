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

import 'package:fiber_database/src/database/recovery/database_recovery.dart';
import 'package:meta/meta.dart';

/// Thrown by `Database.initialize(isRecoveryAllowed: false)` when the file
/// cannot be read with the key the device holds now.
///
/// Opened without recovery, the database never starts over: the file, its
/// `-wal` and `-shm` and the key store stay exactly as they were. Code that
/// runs with no user in front of the screen, such as a job woken by the
/// system right after a reboot, opens it this way: a key store that is not
/// ready yet must never cost the user their data. Stop and try again later;
/// the next open with recovery allowed, at the next launch of the app,
/// decides.
///
/// ```dart
/// try {
///   await Database.initialize(isRecoveryAllowed: false);
/// } on DatabaseUnreadableException {
///   return tryAgainLater();
/// }
/// ```
@immutable
final class DatabaseUnreadableException implements Exception {
  /// Why the file could not be read.
  final DatabaseRecoveryReason reason;

  /// The path of the file, left where it was.
  final String path;

  /// The exception of the file at [path], unreadable for [reason].
  const DatabaseUnreadableException({required this.reason, required this.path});

  @override
  String toString() =>
      'DatabaseUnreadableException(${reason.name}): the database at $path cannot be read with the key '
      'of the device now, and was left as it is.';
}
