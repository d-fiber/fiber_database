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

import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// Whether a write that changed [count] rows changed any.
@internal
bool changesAnyRow(int count) => count > 0;

/// Whether a write that stored [value] changed a row: always.
@internal
bool changesEveryTime(Object? value) => true;

/// What the reads and writes of a `TableClient` share.
///
/// Each family of writes (inserts, upserts, updates, deletes) is a mixin of
/// its own, so that it reads in one file.
@internal
abstract base class TableClientBase<
  T extends Object,
  K extends Object,
  W extends Where<W>,
  U extends Updates<U>,
  D extends Object
> {
  /// The time given to the values of an insert that reads none.
  static final DateTime _noTime = DateTime.utc(1970);

  /// The table in its module.
  @protected
  final TableSession<T, K, W, U, D> session;
  U? _spareUpdates;

  /// The table of [session].
  TableClientBase(this.session);

  /// What the builder knows of the table.
  @protected
  TableShape<T, K, W, U, D> get shape => session.shape;

  /// The name of the table.
  String get name => shape.name;

  /// The row whose key is [id], or `null`.
  T? find(K id) {
    final statement = SqlStatement()
      ..write(session.findText)
      ..addParameters([
        ...shape.encodeKey(id),
        if (shape.expiry case final expiry?) expiry.cutoff(session.owner.now()),
      ]);
    return session.read(statement: statement).firstOrNull;
  }

  /// Runs [write] with the typed update [values] writes.
  ///
  /// The updates object is reused from one call to the next, so that a
  /// counter written at each tap allocates nothing.
  ///
  /// Throws a [DatabaseEmptyUpdateError] when [values] sets nothing.
  @protected
  R withUpdates<R>({required UpdateValues<U> values, required R Function(U updates) write}) {
    final updates = _spareUpdates ?? shape.updates();
    _spareUpdates = null;
    try {
      values(updates);
      if (updates.isEmpty) {
        throw DatabaseEmptyUpdateError(name);
      }
      return write(updates);
    } finally {
      updates.clear();
      _spareUpdates = updates;
    }
  }

  /// The values of an insert of [draft], once the expired rows are purged.
  @protected
  List<Object?> insertValuesOf(D draft) {
    session.maintain();
    final plan = session.plan;
    return plan.insertValues(draft: draft, now: plan.isWritingDraftAlone ? _noTime : session.owner.now());
  }

  /// Runs [write] for each index below [count] with the statement [sql],
  /// all of them or none.
  @protected
  List<R> writeBatch<R>({
    required int count,
    required String sql,
    required R Function(CommonPreparedStatement statement, int index) write,
  }) {
    List<R> run() {
      final statement = session.kept(sql);
      return [for (var index = 0; index < count; index++) write(statement, index)];
    }

    return count == 1 && shape.lists.isEmpty ? run() : session.owner.transaction(run);
  }
}
