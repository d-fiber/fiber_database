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
import 'package:fiber_database/src/table/query/key_selection.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/rows/row_writes.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// The row of one key of a table, reached by `db.notes.key(id)`: nothing
/// runs until one of its operations is called.
///
/// Use it to read, follow, change or delete a row known by its key. It can
/// be kept in a variable and used again, each operation reading the table
/// as it is then:
///
/// ```dart
/// final note = db.notes.key(id);
/// note.get();                                 // the row, or null
/// note.stream().listen(render);               // the row now, then after each write
/// note.update((o) => o.text('Buy oat milk'));
/// note.delete();
/// note.restore();                             // the user tapped undo
/// ```
///
/// A row in the trash of a soft delete, or expired, is not read: [get]
/// gives `null` for it. The writes return a [WriteResult] rather than
/// throw; [KeySelection.of] gives a selection whose `delete` throws when
/// the table refuses it, for a DAO to hand out.
///
/// [T] is the model, [K] the type of its key, [W] its typed columns and
/// [U] its typed updates.
final class KeyQuery<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>>
    extends KeySelection<T> {
  final TableSession<T, K, W, U, Object> _session;

  /// The key of the row.
  final K key;

  /// The row of [key] in the table of [_session].
  @internal
  const KeyQuery({required this._session, required this.key});

  RowWrites<T, K, W, U, Object> get _rows => _session.rows;

  /// The row, or `null` when no live row has the key.
  ///
  /// ```dart
  /// final note = db.notes.key(id).get();
  /// ```
  @override
  T? get() => _rows.read(key);

  /// The row.
  ///
  /// Throws a [StateError] naming the table and the key when no live row
  /// has the key.
  @override
  T require() => get() ?? (throw StateError('No live row of ${_session.shape.name} has the key $key.'));

  /// The row now, or `null`, then again after each write that changes it:
  /// use it for a screen that shows one row and must follow the writes.
  ///
  /// It emits only when the row really changed, as the `stream` of a
  /// query does; pass `isDistinct: false` to get the row after every write
  /// of its tables.
  @override
  Stream<T?> stream({bool isDistinct = true}) =>
      _session.follow(read: () => [?get()], isDistinct: isDistinct).map((rows) => rows.firstOrNull);

  /// 1 when a live row has the key, else 0.
  @override
  int count() => exists() ? 1 : 0;

  /// Whether a live row has the key.
  @override
  bool exists() => _rows.isStored(_session.shape.encodeKey(key));

  /// Deletes the row, and returns how many rows were deleted: 0 when no
  /// row has the key.
  ///
  /// Its lists go with it. A row that another row relates to is kept, and
  /// the delete is [Rejected] with [WriteConflict.foreignKey], unless the
  /// `onDelete` of the relation says otherwise. On a table with soft
  /// delete, the row is kept aside rather than deleted: [restore] brings it
  /// back, [purge] deletes it for good.
  ///
  /// ```dart
  /// db.notes.key(note.id).delete();
  /// db.notes.key(note.id).restore(); // the user tapped undo
  /// ```
  @override
  WriteResult<int> delete() => _rows.delete([key]);

  /// Writes the values [values] writes on the row, and returns how many
  /// rows changed: 0 when no live row has the key.
  ///
  /// A missing row is not [Rejected]: this is the write of a value that
  /// may well be gone, such as a counter of a row the user just deleted,
  /// and the count tells it. It reads nothing first, and is the fastest
  /// update, fit for a counter written at each tap. The `@UpdatedAt` of
  /// the row takes the time of the write, and its `@Version` is
  /// incremented. A value that breaks a rule of its field is [Rejected]
  /// with [WriteConflict.invalid].
  ///
  /// ```dart
  /// db.visits.key(id).update((o) => o..incrementTaps(1)..closedAt(now));
  /// ```
  ///
  /// Throws a [DatabaseEmptyUpdateError] when [values] sets nothing.
  WriteResult<int> update(UpdateValues<U> values) => _rows.updateKey(key: key, values: values);

  /// Brings back the row, which a soft delete kept aside, and returns how
  /// many rows came back: 0 when no deleted row has the key, and on a
  /// table without soft delete.
  WriteResult<int> restore() => _rows.restore([key]);

  /// Deletes the row for good, deleted by a soft delete or not, and
  /// returns how many rows were deleted.
  WriteResult<int> purge() => _rows.purge([key]);
}
