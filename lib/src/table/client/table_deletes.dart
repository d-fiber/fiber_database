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

import 'package:fiber_database/src/table/client/table_client_base.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/trash_cascade.dart';
import 'package:fiber_database/src/table/write/updates.dart';

/// The deletes of a `TableClient`: for good, or aside for a table with
/// soft delete, so that the user can undo it.
base mixin TableDeletes<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    on TableClientBase<T, K, W, U, D> {
  /// Deletes the row with the key of [row], and returns how many rows were
  /// deleted: 0 when no row has that key.
  ///
  /// Its lists go with it. A row that another row relates to is kept, and
  /// the delete is [Rejected] with `WriteConflict.foreignKey`, unless the
  /// `onDelete` of the relation says otherwise. On a table with soft
  /// delete, the row is kept aside rather than deleted: [restore] brings it
  /// back, [purge] deletes it for good.
  ///
  /// ```dart
  /// db.notes.delete(note);
  /// db.notes.restore(note.id); // the user tapped undo
  /// ```
  WriteResult<int> delete(T row) => deleteEach([shape.keyOf(row)]);

  /// Deletes the rows whose keys are [keys], and returns how many; a key
  /// that names no row is passed over. On a table with soft delete, the
  /// rows are kept aside rather than deleted.
  WriteResult<int> deleteEach(List<K> keys) =>
      shape.isSoftDelete ? _setDeleted(keys: keys, isDeleted: true) : _deleteForGood(keys);

  /// Brings back the row whose key is [id], which a soft delete kept
  /// aside, and returns how many rows came back: 0 when no deleted row has
  /// that key, and on a table without soft delete.
  WriteResult<int> restore(K id) => shape.isSoftDelete ? _setDeleted(keys: [id], isDeleted: false) : const Written(0);

  /// Deletes for good the row whose key is [id], deleted by a soft delete
  /// or not, and returns how many rows were deleted.
  WriteResult<int> purge(K id) => _deleteForGood([id]);

  /// Deletes the rows older than the `expiresAfter` of the table, and
  /// returns how many: 0 for a table whose rows never expire.
  ///
  /// The table runs it when it opens, and on its first write of each day,
  /// so an app rarely calls it.
  int purgeExpired() => session.purgeExpired();

  WriteResult<int> _deleteForGood(List<K> keys) {
    if (keys.isEmpty) return const Written(0);
    session.maintain();
    if (keys.length == 1) {
      return session.capture(
        write: () => session.runKept(sql: session.writes.delete, parameters: shape.encodeKey(keys.single)),
        changed: changesAnyRow,
        isDeleting: true,
      );
    }
    int deleteChunk(List<K> chunk) {
      final statement = SqlStatement()
        ..write('DELETE FROM ')
        ..writeIdentifier(shape.name)
        ..write(' AS ')
        ..writeIdentifier(TableSession.alias)
        ..write(' WHERE ');
      _keysIn(chunk).writeTo(statement);
      return session.run(statement);
    }

    return session.capture(
      write: () => _chunked(keys: keys, write: deleteChunk),
      changed: changesAnyRow,
      isDeleting: true,
    );
  }

  WriteResult<int> _setDeleted({required List<K> keys, required bool isDeleted}) {
    if (keys.isEmpty) return const Written(0);
    session.maintain();
    final cascade = TrashCascade.of(session.database);
    final table = shape.name;
    final stamp = isDeleted ? cascade.stamp(table: table, now: session.owner.now().microsecondsSinceEpoch) : null;
    int markChunk(List<K> chunk) {
      final statement = SqlStatement()
        ..write('UPDATE ')
        ..writeIdentifier(table)
        ..write(' AS ')
        ..writeIdentifier(TableSession.alias)
        ..write(' SET ')
        ..writeIdentifier(NodeShape.deletedColumn)
        ..write(' = ')
        ..writeParameter(stamp)
        ..write(' WHERE ');
      Conjunction([
        _keysIn(chunk),
        NullCheck(
          column: const ColumnRef(alias: TableSession.alias, name: NodeShape.deletedColumn),
          isNull: isDeleted,
        ),
      ]).writeTo(statement);
      return session.run(statement);
    }

    if (!cascade.hasChildren(table)) {
      return session.capture(
        write: () => _chunked(keys: keys, write: markChunk),
        changed: changesAnyRow,
      );
    }
    int markAll() {
      if (stamp != null) {
        final count = _chunked(keys: keys, write: markChunk);
        if (count > 0) cascade.trash(table: table, stamp: stamp);
        return count;
      }
      final where = SqlStatement();
      _keysIn(keys).writeTo(where);
      final restored = cascade.trashedRows(table: table, where: where.text, parameters: where.parameters);
      final count = _chunked(keys: keys, write: markChunk);
      if (count > 0) cascade.restore(table: table, restored: restored);
      return count;
    }

    return session.capture(write: () => session.owner.transaction(markAll), changed: changesAnyRow);
  }

  Condition _keysIn(List<K> keys) => KeyMembership(
    columns: [for (final column in shape.keyColumnNames) ColumnRef(alias: TableSession.alias, name: column)],
    keys: [for (final key in keys) shape.encodeKey(key)],
  );

  /// Runs [write] on [keys] in chunks small enough for one statement, all
  /// of them or none.
  int _chunked({required List<K> keys, required int Function(List<K> chunk) write}) {
    const size = 500;
    if (shape.keyColumnNames.length == 1 || keys.length <= size) {
      return write(keys);
    }
    return session.owner.transaction(() {
      var count = 0;
      for (var start = 0; start < keys.length; start += size) {
        final end = start + size < keys.length ? start + size : keys.length;
        count += write(keys.sublist(start, end));
      }
      return count;
    });
  }
}
