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
import 'package:fiber_database/src/table/field/field.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// Picks the columns of a unique index of a table, the business key a
/// unique save finds the row to replace by, such as `(o) => [o.isbn]`.
typedef UniquePick<W extends Where<W>> = List<TableField<Object>> Function(W o);

/// The row of a table that holds the same values as a draft in a group of
/// unique columns, reached by `db.books.unique((o) => [o.isbn])`.
///
/// Use it when a row is known by something other than its key, such as
/// the ISBN of a book synced from a server: [save] and [merge] write the
/// draft as a new row, or over the row already there. The columns are a
/// `@Unique` field, a group of `@Table(unique: ...)` or the key.
///
/// ```dart
/// db.books.unique((o) => [o.isbn]).save(BookDraft(isbn: isbn, title: title));
/// db.cells.unique((o) => [o.screen, o.cell]).merge(
///   Cell(screen: screen, cell: cell, taps: 1),
///   onUpdate: (u) => u.incrementTaps(1),
/// );
/// ```
///
/// Its writes throw a [DatabaseNotUniqueError] when no unique index of the
/// table covers exactly the columns picked.
final class UniqueColumns<
  T extends Object,
  K extends Object,
  W extends Where<W>,
  U extends Updates<U>,
  D extends Object
> {
  final TableSession<T, K, W, U, D> _session;
  final UniquePick<W> _pick;

  /// The columns [_pick] picks in the table of [_session].
  @internal
  const UniqueColumns({required this._session, required this._pick});

  /// Writes [draft] as a new row, or over the row that holds the same
  /// values in these columns, and returns the row as stored.
  ///
  /// Without [onUpdate], the row it replaces keeps its key and its
  /// `@CreatedAt`, and takes every other value of [draft]. With
  /// [onUpdate], it keeps every value but those [onUpdate] writes, such as
  /// a counter added to; [merge] does the same when the stored row is not
  /// needed. In both cases the lists of [draft] replace the lists of the
  /// row, in the same transaction, and a row deleted by a soft delete or
  /// expired is written again as a live row. A value that breaks a rule of
  /// its field is [Rejected] with [WriteConflict.invalid].
  ///
  /// ```dart
  /// db.cells.unique((o) => [o.screen, o.cell]).save(
  ///   Cell(screen: screen, cell: cell, taps: 1),
  ///   onUpdate: (u) => u.incrementTaps(1),
  /// );
  /// ```
  ///
  /// Throws a [DatabaseNotUniqueError] when no unique index of the table
  /// covers exactly these columns, and a [DatabaseEmptyUpdateError] when
  /// [onUpdate] sets nothing.
  WriteResult<T> save(D draft, {UpdateValues<U>? onUpdate}) =>
      _session.rows.saveUnique(draft: draft, group: _group(), onUpdate: onUpdate);

  /// Writes [draft] as a new row, or writes what [onUpdate] writes over
  /// the row that holds the same values in these columns, and returns how
  /// many rows it wrote, 1.
  ///
  /// Use it for a counter written often, such as taps on a screen, whose
  /// stored row the caller does not need: it is cheaper than [save]. The
  /// lists of [draft] are not written.
  ///
  /// ```dart
  /// db.cells.unique((o) => [o.screen, o.cell]).merge(
  ///   Cell(screen: screen, cell: cell, taps: 1),
  ///   onUpdate: (u) => u.incrementTaps(1),
  /// );
  /// ```
  ///
  /// Throws a [DatabaseNotUniqueError] when no unique index of the table
  /// covers exactly these columns, and a [DatabaseEmptyUpdateError] when
  /// [onUpdate] sets nothing.
  WriteResult<int> merge(D draft, {required UpdateValues<U> onUpdate}) =>
      _session.rows.mergeUnique(draft: draft, group: _group(), onUpdate: onUpdate);

  /// The index of the conflict group of the columns picked.
  int _group() {
    final fields = _pick(_session.shape.where(TableSession.alias));
    final groups = _session.writes.conflictGroups;
    for (var index = 0; index < groups.length; index++) {
      if (_covers(group: groups[index], fields: fields)) return index;
    }
    throw DatabaseNotUniqueError(
      table: _session.shape.name,
      columns: fields.map((field) => field.column.name).toList(),
    );
  }

  static bool _covers({required List<String> group, required List<TableField<Object>> fields}) {
    if (group.length != fields.length) return false;
    for (final field in fields) {
      if (!group.contains(field.column.name)) return false;
    }
    return true;
  }
}
