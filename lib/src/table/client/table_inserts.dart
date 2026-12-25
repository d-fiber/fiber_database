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

import 'package:fiber_database/src/devtools/query_log.dart';
import 'package:fiber_database/src/table/client/table_client_base.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:sqlite3/common.dart';

/// The inserts of a `TableClient`: one draft, or several at once.
base mixin TableInserts<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    on TableClientBase<T, K, W, U, D> {
  /// Writes [draft] as a new row, with its lists, and returns the row as
  /// stored, with the key the table gave it and the times it keeps.
  ///
  /// A related row the draft holds must already be stored: else the write
  /// is [Rejected] with `WriteConflict.foreignKey`.
  ///
  /// ```dart
  /// final note = db.notes.insert(const NoteDraft(text: 'Buy milk')).orThrow();
  /// note.id; // the key the table gave it
  /// ```
  WriteResult<T> insert(D draft) {
    if (shape.lists.isNotEmpty) {
      return insertAll([draft]).map((rows) => rows.single);
    }
    final values = insertValuesOf(draft);
    final plan = session.plan;
    if (plan.check(values: values, columns: plan.insertColumns) case final violation?) {
      return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
    }
    return session.capture(
      write: () {
        final sql = session.writes.insert;
        final statement = session.kept(sql);
        return shape.storedDraft(
          RowValues(
            queryLog.timed(
              sql: sql,
              run: () => _inserted(statement: statement, values: values),
            ),
          ),
          draft,
        );
      },
      changed: changesEveryTime,
    );
  }

  /// Writes [drafts] as new rows, all or none, and returns the rows as
  /// stored, in order.
  WriteResult<List<T>> insertAll(List<D> drafts) {
    if (drafts.isEmpty) return const Written([]);
    session.maintain();
    final now = session.owner.now();
    final plan = session.plan;
    final values = [for (final draft in drafts) plan.insertValues(draft: draft, now: now)];
    for (final row in values) {
      if (plan.check(values: row, columns: plan.insertColumns) case final violation?) {
        return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
      }
    }
    return session.capture(
      write: () => writeBatch(
        count: drafts.length,
        sql: session.writes.insert,
        write: (statement, index) {
          final draft = drafts[index];
          final row = RowValues(_inserted(statement: statement, values: values[index]));
          final stored = shape.storedDraft(row, draft);
          if (shape.writeDraftLists case final lists?) {
            session.links.write(
              owner: shape.encodeKey(shape.keyOf(stored)).single,
              items: lists(draft),
              isReplacing: false,
            );
          }
          return stored;
        },
      ),
      changed: changesEveryTime,
    );
  }

  /// Inserts [values] with [statement], and returns the row stored.
  List<Object?> _inserted({required CommonPreparedStatement statement, required List<Object?> values}) {
    final plan = session.plan;
    if (!plan.isRowKnownOnInsert) return statement.select(values).rows.single;
    statement.execute(values);
    return plan.insertedRow(values: values, rowId: session.database.lastInsertRowId);
  }
}
