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

import 'package:fiber_database/src/database/clock/database_clock.dart';
import 'package:fiber_database/src/database/lease/database_connection.dart';
import 'package:fiber_database/src/database/module/database_module.dart';
import 'package:fiber_observable/fiber_observable.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// A package's hold on the app database, until it is released.
///
/// A package gets one from `Database.open()` when it starts and releases it
/// when it is disposed. The database closes with the last lease, so a
/// package never closes it under another one.
///
/// ```dart
/// final lease = await Database.open(module: const CartModule());
/// final rows = lease.database.select('SELECT name FROM cart_items');
/// lease.release();
/// ```
final class DatabaseLease {
  /// The module this lease was taken for, its tables up to date.
  final DatabaseModule module;

  /// Where the tables of this lease read the time, the clock of the system
  /// unless a test gave another one.
  final DatabaseClock clock;
  DatabaseConnection? _connection;
  final List<void Function()> _onRelease = [];

  /// A lease of [module] on [connection], created by `Database` only.
  @internal
  DatabaseLease({required this.module, required DatabaseConnection connection, this.clock = systemClock})
    : _connection = connection {
    connection.acquire();
  }

  /// Whether [release] was called, or `Database.reset()` closed the
  /// database in a test.
  bool get isReleased => _connection?.isClosed ?? true;

  /// The database, to read and write the tables of [module].
  ///
  /// Every module shares it: touch only the tables of [module], and never
  /// close it.
  ///
  /// Throws a [NotInitializedError] after [release], and after
  /// `Database.reset()` in a test: take a new lease with `Database.open`.
  CommonDatabase get database {
    final connection = _connection;
    if (connection == null || connection.isClosed) {
      throw NotInitializedError(
        name: 'DatabaseLease',
        remedy: 'the lease was released; take a new one with Database.open(module:)',
      );
    }
    return connection.database;
  }

  /// How many callbacks of [whenReleased] wait for the release, for the
  /// tests.
  @internal
  int get releaseCallbacks => _onRelease.length;

  /// Calls [callback] when this lease is released, before the database may
  /// close, and returns what forgets it, for a stream cancelled before.
  @internal
  void Function() whenReleased(void Function() callback) {
    _onRelease.add(callback);
    return () => _onRelease.remove(callback);
  }

  /// Gives this lease back; the database closes with the last one.
  ///
  /// Calling it again does nothing.
  void release() {
    final connection = _connection;
    if (connection == null) return;
    _connection = null;
    final callbacks = [..._onRelease];
    _onRelease.clear();
    for (final callback in callbacks) {
      callback();
    }
    connection.release();
  }
}
