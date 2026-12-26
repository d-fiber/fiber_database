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
import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/write/result/rule_broken_exception.dart';
import 'package:fiber_database/src/table/write/result/stale_write_exception.dart';
import 'package:fiber_database/src/table/write/result/violation.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/rows/row_writes_base.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The saves of a table: write a row, or replace the one already there
/// with the same key or the same values in a unique group of columns.
@internal
base mixin RowSaves<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    on RowWritesBase<T, K, W, U, D> {
  /// Writes [rows], each one replacing the row with the same key, all or
  /// none, and returns the rows as stored.
  WriteResult<List<T>> save(List<T> rows) {
    if (rows.isEmpty) return const Written([]);
    session.maintain();
    final now = session.owner.now();
    final plan = session.plan;
    final values = rows.map((row) => plan.modelValues(row: row, now: now)).toList();
    for (final row in values) {
      if (plan.check(values: row, columns: shape.columns) case final violation?) {
        return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
      }
    }
    return session.capture(
      write: () => writeBatch(
        count: rows.length,
        sql: session.writes.save,
        write: (statement, index) {
          final value = rows[index];
          final row = RowValues(_saved(statement: statement, values: values[index]));
          final stored = shape.stored(row, value);
          if (shape.writeLists case final lists?) {
            session.links.write(
              owner: shape.encodeKey(shape.keyOf(value)).single,
              items: lists(value),
              isReplacing: true,
            );
          }
          return stored;
        },
      ),
      changed: changesEveryTime,
    );
  }

  /// Saves [values] with [statement], and returns the row stored.
  ///
  /// Throws a [StaleWriteException] when the row stored holds another
  /// version.
  List<Object?> _saved({required CommonPreparedStatement statement, required List<Object?> values}) {
    final plan = session.plan;
    if (plan.isRowKnownOnUpsert) {
      statement.execute(values);
      return plan.upsertedRow(values);
    }
    final answered = statement.select(values).rows;
    if (answered.isEmpty) {
      throw const StaleWriteException();
    }
    return answered.single;
  }

  /// Writes [draft] as a new row, or over the row that holds the same
  /// values in the conflict group at [group], and returns the row as
  /// stored: with [onUpdate], only the values it writes change on the row
  /// already there.
  ///
  /// Throws a [DatabaseEmptyUpdateError] when [onUpdate] sets nothing.
  WriteResult<T> saveUnique({required D draft, required int group, UpdateValues<U>? onUpdate}) {
    final updates = onUpdate == null ? null : _updatesOf(onUpdate);
    final inserted = insertValuesOf(draft);
    if (_upsertViolation(values: inserted, updates: updates) case final violation?) {
      return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
    }
    final values = updates == null
        ? inserted
        : session.plan.upsertUpdatingParameters(values: inserted, updates: updates);
    final writes = session.writes;
    final sql = updates == null
        ? writes.uniqueSave(group)
        : writes.upsertUpdating(group: group, isReturning: true).of(updates);
    final checked = updates == null ? const <String>[] : session.plan.ruledColumnsOf(updates.added);
    T write() {
      final statement = session.kept(sql);
      final answered = queryLog.timed(sql: sql, run: () => statement.select(values).rows.single);
      if (checked.isNotEmpty) {
        final plan = session.plan;
        if (plan.check(values: checked.map((column) => answered[plan.indexOf(column)]).toList(), columns: checked)
            case final violation?) {
          throw RuleBrokenException(violation);
        }
      }
      final row = RowValues(answered);
      final stored = shape.storedDraft(row, draft);
      if (shape.writeDraftLists case final lists?) {
        session.links.write(owner: shape.encodeKey(shape.keyOf(stored)).single, items: lists(draft), isReplacing: true);
      }
      return updates == null ? stored : read(shape.keyOf(stored)) ?? stored;
    }

    return session.capture(
      write: () => checked.isEmpty && shape.lists.isEmpty ? write() : session.owner.transaction(write),
      changed: changesEveryTime,
    );
  }

  /// Writes [draft] as a new row, or writes what [onUpdate] writes over
  /// the row that holds the same values in the conflict group at [group],
  /// and returns how many rows it wrote, 1. The lists of [draft] are not
  /// written.
  ///
  /// Throws a [DatabaseEmptyUpdateError] when [onUpdate] sets nothing.
  WriteResult<int> mergeUnique({required D draft, required int group, required UpdateValues<U> onUpdate}) =>
      withUpdates(
        values: onUpdate,
        write: (updates) {
          final inserted = insertValuesOf(draft);
          if (_upsertViolation(values: inserted, updates: updates) case final violation?) {
            return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
          }
          final sql = session.writes.upsertUpdating(group: group, isReturning: false).of(updates);
          final parameters = session.plan.upsertUpdatingParameters(values: inserted, updates: updates);
          return session.capture(
            write: () => session.checkedWrite(
              checked: session.plan.ruledColumnsOf(updates.added),
              execute: () => session.runKept(sql: sql, parameters: parameters),
              select: () => session.selectKept(sql: sql, parameters: parameters),
            ),
            changed: changesAnyRow,
          );
        },
      );

  /// The typed update [values] writes.
  ///
  /// Throws a [DatabaseEmptyUpdateError] when it sets nothing.
  U _updatesOf(UpdateValues<U> values) {
    final updates = values(shape.updates());
    if (updates.isEmpty) {
      throw DatabaseEmptyUpdateError(name);
    }
    return updates;
  }

  /// The first value of [values], an insert, or of [updates] that breaks
  /// a rule of its field, or `null`.
  Violation? _upsertViolation({required List<Object?> values, required U? updates}) {
    final plan = session.plan;
    return plan.check(values: values, columns: plan.insertColumns) ??
        (updates == null ? null : plan.checkUpdates(updates));
  }
}
