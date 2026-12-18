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
import 'package:sqlite3/common.dart';

/// The open database of the app and the number of leases held on it.
@internal
final class DatabaseConnection {
  /// The open database, shared by every module.
  final CommonDatabase database;

  /// Called after each release, to close [database] once nothing holds it.
  final void Function() onRelease;

  /// How many leases are held on [database] now, 0 or more.
  int leases = 0;

  /// Whether a lease or `Database.open()` ever held this connection, so a
  /// database opened by `Database.initialize()` is not closed before its
  /// first lease.
  bool isClaimed = false;

  /// Whether `Database.reset()` closed [database], so that the leases taken
  /// before it hold nothing anymore.
  bool isClosed = false;

  /// The connection to [database], which calls [onRelease] after each
  /// release.
  DatabaseConnection({required this.database, required this.onRelease});

  /// Whether nothing holds [database] anymore.
  bool get isUnused => isClaimed && leases == 0;

  /// Counts one more lease of [database].
  void acquire() {
    leases++;
    isClaimed = true;
  }

  /// Counts one lease less, then calls [onRelease]; does nothing once
  /// [close] ran.
  void release() {
    if (isClosed) return;
    leases--;
    onRelease();
  }

  /// Forgets every lease, for `Database.reset()`, which closes [database].
  void close() {
    isClosed = true;
    leases = 0;
  }
}
