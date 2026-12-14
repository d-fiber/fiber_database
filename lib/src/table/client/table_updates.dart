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
import 'package:fiber_database/src/table/client/table_client_base.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/write/result/stale_write_exception.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/updates.dart';

/// The updates of a `TableClient` by key: some values of one row, or the
/// whole model.
base mixin TableUpdates<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    on TableClientBase<T, K, W, U, D> {
  /// Writes the values [values] writes on the row whose key is [key], and
  /// returns how many rows changed: 0 when no row has that key.
  ///
  /// Unlike [update], a missing row is not [Rejected]: this is the write of
  /// a value that may well be gone, such as a counter of a row the user
  /// just deleted, and the count tells it.
  ///
  /// Use it to change a few values of a row known by its key without
  /// reading it first; it is the fastest update, fit for a counter written
  /// at each tap. The `@UpdatedAt` of the row takes the time of the write,
  /// and its `@Version` is incremented. A value that breaks a rule of its
  /// field is [Rejected] with `WriteConflict.invalid`.
  ///
  /// ```dart
  /// db.visits.updateByKey(
  ///   key: id,
  ///   values: (o) => o..incrementTaps(1)..closedAt(now),
  /// );
  /// ```
  ///
  /// Throws a [DatabaseEmptyUpdateError] when [values] sets nothing.
  WriteResult<int> updateByKey({required K key, required UpdateValues<U> values}) => withUpdates(
    values: values,
    write: (updates) {
      final plan = session.plan;
      if (plan.checkUpdates(updates) case final violation?) {
        return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
      }
      session.maintain();
      final sql = session.writes.updateByKey.of(updates);
      final parameters = plan.keyedUpdateParameters(
        now: session.owner.now(),
        updates: updates,
        key: shape.encodeKey(key),
      );
      return session.capture(
        write: () => session.checkedWrite(
          checked: plan.ruledColumnsOf(updates.added),
          execute: () => session.runKept(sql: sql, parameters: parameters),
          select: () => session.selectKept(sql: sql, parameters: parameters),
        ),
        changed: changesAnyRow,
      );
    },
  );

  /// Writes every value of [row], and its lists, over the row with the
  /// same key, and returns how many rows changed, 1.
  ///
  /// When no row has that key, or the row is in the trash or expired, the
  /// write is [Rejected] with `WriteConflict.missing`: the model was
  /// deleted since it was read, so writing it would silently do nothing.
  /// Use `upsert` to write it whether it is stored or not.
  ///
  /// A model with a `@Version` is written only when nobody changed the row
  /// since it was read; else the write is [Rejected] with
  /// `WriteConflict.stale`. Its `@UpdatedAt` takes the time of the write.
  ///
  /// ```dart
  /// db.notes.update(note.copyWith(text: 'Buy oat milk')).orThrow();
  /// ```
  WriteResult<int> update(T row) {
    session.maintain();
    final plan = session.plan;
    final now = session.owner.now();
    final values = plan.modelValues(row: row, now: now);
    final columns = shape.columns;
    if (plan.check(values: values, columns: columns) case final violation?) {
      return Rejected(table: name, conflict: WriteConflict.invalid, violation: violation);
    }
    final key = shape.encodeKey(shape.keyOf(row));
    final version = shape.version;
    final writes = session.writes;
    int write() {
      final count = session.runKept(
        sql: writes.update,
        parameters: writes.updateParameters(values: values, key: key, now: now),
      );
      if (count == 0 && version != null && _exists(key)) {
        throw const StaleWriteException();
      }
      final lists = shape.writeLists;
      if (count > 0 && lists != null) {
        session.links.write(owner: key.single, items: lists(row), isReplacing: true);
      }
      return count;
    }

    return _foundOrMissing(
      session.capture(
        write: () => shape.lists.isEmpty && version == null ? write() : session.owner.transaction(write),
        changed: changesAnyRow,
      ),
    );
  }

  /// [result], or a rejection when it changed no row: the key names no
  /// live row.
  WriteResult<int> _foundOrMissing(WriteResult<int> result) =>
      result is Written<int> && result.value == 0 ? Rejected(table: name, conflict: WriteConflict.missing) : result;

  bool _exists(List<Object> key) {
    final statement = SqlStatement()
      ..write('SELECT EXISTS (SELECT 1 FROM ')
      ..writeIdentifier(shape.name)
      ..write(' AS ')
      ..writeIdentifier(TableSession.alias)
      ..write(' WHERE ');
    final keyed = KeyMembership(
      columns: [for (final column in shape.keyColumnNames) ColumnRef(alias: TableSession.alias, name: column)],
      keys: [key],
    );
    (bothOf(condition: keyed, also: session.visibility()) ?? keyed).writeTo(statement);
    statement.write(')');
    return session.readValue(statement) == 1;
  }
}
