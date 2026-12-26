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

import 'dart:async';

import 'package:fiber_database/src/database/lease/database_lease.dart';
import 'package:fiber_database/src/table/change/follow_loop_guard.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The tables changed through the typed tables of one database, announced
/// to the queries that follow them.
///
/// A write is announced once it is kept, so a transaction rolled back
/// announces nothing. The writes made close together are announced once,
/// so that a burst of writes reads a followed query again once.
@internal
final class TableChanges {
  static final Expando<TableChanges> _all = Expando('the table changes');
  final StreamController<Set<String>> _changes = StreamController.broadcast(sync: true);
  final List<Set<String>> _transactions = [];
  final Set<String> _kept = {};
  bool _isScheduled = false;
  bool _isFollowedInside = false;

  TableChanges._();

  /// The changes of [database], created at the first call.
  factory TableChanges.of(CommonDatabase database) => _all[database] ??= TableChanges._();

  /// Ends the announcements of [database], which closes: every query that
  /// follows one of its tables ends.
  static void closeOf(CommonDatabase database) {
    _all[database]?._close();
    _all[database] = null;
  }

  /// How many `transaction()` calls are running on the database.
  int get depth => _transactions.length;

  /// Whether a query follows one of the tables, for the tests.
  @visibleForTesting
  bool get isFollowed => _changes.hasListener;

  /// An event each time one of [tables] changes while [lease] is held.
  ///
  /// It ends when the database closes, and as soon as [lease] is released,
  /// since the tables can no longer be read through it.
  ///
  /// A listener that starts inside a transaction has read its rows before
  /// they are kept: if the transaction rolls back, its tables are announced
  /// anyway, so that the listener reads the rows that stayed.
  Stream<void> seenBy({required DatabaseLease lease, required Set<String> tables}) => Stream<void>.multi((listener) {
    if (_transactions.isNotEmpty) {
      _isFollowedInside = true;
    }
    final subscription = _changes.stream.listen((changed) {
      if (changed.any(tables.contains)) {
        listener.addSync(null);
      }
    });
    final forget = lease.whenReleased(() {
      listener.closeSync();
      unawaited(subscription.cancel());
    });
    subscription.onDone(() {
      forget();
      listener.closeSync();
    });
    listener.onCancel = () {
      forget();
      return subscription.cancel();
    };
  });

  /// Announces that [tables] changed, soon or at the end of the running
  /// transaction.
  void touched(Iterable<String> tables) {
    assert(() {
      followLoopGuard.touched(tables);
      return true;
    }(), '');
    if (_transactions.isEmpty) {
      _keep(tables);
    } else {
      _transactions.last.addAll(tables);
    }
  }

  /// Starts a `transaction()`, or a savepoint inside one.
  void begin() => _transactions.add({});

  /// Ends the innermost `transaction()`: its tables go to the transaction
  /// around it when [isCommitted], or are announced when it is the outermost
  /// one, and are forgotten when it rolled back.
  void end(bool isCommitted) {
    final tables = _transactions.removeLast();
    if (isCommitted || _isFollowedInside) {
      if (_transactions.isEmpty) {
        _keep(tables);
      } else {
        _transactions.last.addAll(tables);
      }
    }
    if (_transactions.isEmpty) {
      _isFollowedInside = false;
    }
  }

  void _keep(Iterable<String> tables) {
    if (tables.isEmpty || !_changes.hasListener || _changes.isClosed) return;
    _kept.addAll(tables);
    if (!_isScheduled) {
      _isScheduled = true;
      scheduleMicrotask(_announce);
    }
  }

  void _announce() {
    _isScheduled = false;
    final tables = Set<String>.unmodifiable(_kept);
    _kept.clear();
    if (!_changes.isClosed) {
      _changes.add(tables);
    }
  }

  void _close() {
    _kept.clear();
    unawaited(_changes.close());
  }
}
