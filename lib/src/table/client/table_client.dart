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

import 'package:fiber_database/src/table/client/expired_rows.dart';
import 'package:fiber_database/src/table/client/unique_columns.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/join/plan/join_plan.dart';
import 'package:fiber_database/src/table/join/plan/join_side.dart';
import 'package:fiber_database/src/table/join/query/join_query2.dart';
import 'package:fiber_database/src/table/join/source/join_source.dart';
import 'package:fiber_database/src/table/join/source/joinable.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/query/aggregate/grouped_query.dart';
import 'package:fiber_database/src/table/query/key_query.dart';
import 'package:fiber_database/src/table/query/page/table_page.dart';
import 'package:fiber_database/src/table/query/page/table_page_request.dart';
import 'package:fiber_database/src/table/query/query.dart';
import 'package:fiber_database/src/table/query/search_query.dart';
import 'package:fiber_database/src/table/query/select/select_query.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/relation/including_query.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/transfer/table_export.dart';
import 'package:fiber_database/src/table/transfer/table_transfer.dart';
import 'package:fiber_database/src/table/transfer/transfer_problem.dart';
import 'package:fiber_database/src/table/transfer/transfer_result.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// A table of a package, whose rows are read and written as its model.
///
/// The builder writes one for each `@Table` class, reached through the
/// generated `<Package>Tables`. Use it to read and write the rows without
/// SQL: a column that does not exist or a value of the wrong type does not
/// compile.
///
/// ```dart
/// final db = NotesTables();
/// await db.initialize();
/// final note = db.notes.insert(const NoteDraft(text: 'Buy milk')).orThrow();
/// final pinned = db.notes
///     .where((o) => o.pinnedAt.isNotNull())
///     .order(column: (o) => o.pinnedAt, isDescending: true)
///     .get();
/// db.notes.key(note.id).delete();
/// ```
///
/// A read or a write goes through a selector, then an operation: [all],
/// [key], [keys], [where], [order], [trashed] and [expired] say which rows,
/// `get`, `stream`, `count`, `exists`, `update` and `delete` what to do
/// with them. Each row comes with its related rows and its lists. [join]
/// and [leftJoin] read two tables side by side.
///
/// The table itself writes one row: [insert] a draft, [save] a row in
/// place of the one with its key, [update] a row that must exist.
/// `all.insert` and `all.save` write several at once, and [unique] writes
/// by a business key. Each write returns a [WriteResult] instead of
/// throwing: a [Rejected] tells why a write would break a rule of the
/// table, such as a `@Unique` column already taken, a related row that
/// does not exist, a `@TextLength` or an older `@Version`. A model and its
/// lists are written together or not at all.
///
/// [T] is the model, [K] the type of its key, [U] its typed updates, and
/// [D] what an insert takes: the model itself, or the generated draft
/// without key when the table gives the key.
final class TableClient<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    implements Joinable<T, W> {
  /// The table in its module.
  @internal
  final TableSession<T, K, W, U, D> session;

  /// The table of [shape] in [database].
  TableClient({required ModuleDatabase database, required TableShape<T, K, W, U, D> shape})
    : session = TableSession(owner: database, shape: shape);

  /// What the builder knows of the table.
  @internal
  TableShape<T, K, W, U, D> get shape => session.shape;

  /// The name of the table.
  String get name => shape.name;

  /// The tables of the module this table belongs to, for the generated
  /// code.
  @internal
  ModuleDatabase get owner => session.owner;

  @override
  JoinSource<T, W> get joinSource => JoinSource(owner: session.owner, shape: shape, where: shape.where);

  /// Every row: read them, delete them all with `all.delete()`, or write
  /// several at once with `all.save(rows)` and `all.insert(drafts)`.
  Query<T, W, U, D> get all => Query(session);

  /// The row whose key is [key]: `get` reads it, `stream` follows it,
  /// `update` and `delete` write it, `restore` and `purge` undo or end a
  /// soft delete.
  ///
  /// ```dart
  /// final note = db.notes.key(id).get();
  /// db.notes.key(id).update((o) => o.text('Buy oat milk'));
  /// db.notes.key(id).delete();
  /// ```
  KeyQuery<T, K, W, U> key(K key) => KeyQuery(session: session, key: key);

  /// The rows whose keys are [keys], as a filtered query: a key that names
  /// no row is passed over.
  ///
  /// ```dart
  /// db.notes.keys(selected).delete();
  /// ```
  FilteredQuery<T, W, U> keys(List<K> keys) => all.narrowed(
    keys.isEmpty
        ? const MatchesNothing()
        : KeyMembership(
            columns: shape.keyColumnNames.map((column) => ColumnRef(alias: TableSession.alias, name: column)).toList(),
            keys: keys.map((key) => shape.encodeKey(key)).toList(),
          ),
  );

  /// The row that holds the same values as a draft in the unique columns
  /// [pick] picks, for a write by a business key.
  ///
  /// ```dart
  /// db.books.unique((o) => [o.isbn]).save(BookDraft(isbn: isbn, title: title));
  /// ```
  UniqueColumns<T, K, W, U, D> unique(UniquePick<W> pick) => UniqueColumns(session: session, pick: pick);

  /// The rows older than the `expiresAfter` of the table, which
  /// `expired.purge()` deletes; none for a table whose rows never expire.
  ExpiredRows get expired => ExpiredRows(session);

  /// The rows a soft delete kept aside, for a table with
  /// `@Table(isSoftDelete: true)`: `get` reads them, `delete` deletes them
  /// for good, for example to empty a trash screen.
  ///
  /// It reads nothing on a table without soft delete.
  FilteredQuery<T, W, U> get trashed => all.inScope(scope: RowScope.trashed, isSoft: shape.isSoftDelete);

  /// The rows that meet every condition [filter] writes.
  FilteredQuery<T, W, U> where(Filter<W> filter) => all.where(filter);

  /// Every row, in the order of [column], the greatest first when
  /// [isDescending].
  SortedQuery<T, W, U> order({required ColumnPick<W> column, bool isDescending = false}) =>
      all.order(column: column, isDescending: isDescending);

  /// The value of the column [column] of every row.
  SelectQuery<V> select<V>(ValuePick<W, V> column) => all.select(column);

  /// Every row in groups of the same value of [key].
  GroupedQuery<W, V> groupBy<V>(ValuePick<W, V> key) => all.groupBy(key);

  /// Every row with the rows of the reverse relation [link].
  IncludingQuery<T, I> including<I extends Object>(IncludePick<W, I> link) => all.including(link);

  /// The page [request] asks for, of every row.
  TablePage<T> page(TablePageRequest request) => all.page(request);

  /// The rows of this table side by side with the rows of [other] that
  /// meet every condition [on] writes, a row of this table read once for
  /// each row of [other] it matches.
  ///
  /// Use it to read two tables together when no field declares the
  /// relation. [on] compares their columns, most often a column holding a
  /// key with the key of the other table:
  ///
  /// ```dart
  /// db.books.join(
  ///   other: db.people,
  ///   on: (first, second) =>
  ///       first.editorId.eqColumn(second.id),
  /// );
  /// ```
  ///
  /// Throws a `DatabaseEmptyFilterError` when [on] writes no condition.
  JoinQuery2<T, W, B, WB> join<B extends Object, WB extends Where<WB>>({
    required Joinable<B, WB> other,
    required JoinFilter2<W, WB> on,
  }) {
    final source = other.joinSource;
    return _joining(source: source, read: source.shape.read, isOptional: false, on: on);
  }

  /// The rows of this table side by side with the rows of [other] that
  /// meet every condition [on] writes, or with `null` when no row of
  /// [other] does.
  ///
  /// The conditions of [on] name the columns of this table and of [other]
  /// itself, not those of the rows [other] relates to.
  ///
  /// Throws a `DatabaseEmptyFilterError` when [on] writes no condition.
  JoinQuery2<T, W, B?, WB> leftJoin<B extends Object, WB extends Where<WB>>({
    required Joinable<B, WB> other,
    required JoinFilter2<W, WB> on,
  }) {
    final source = other.joinSource;
    return _joining(
      source: source,
      read: optionalReader(shape: source.shape, alias: 't1'),
      isOptional: true,
      on: on,
    );
  }

  JoinQuery2<T, W, B, WB> _joining<B extends Object?, WB extends Where<WB>>({
    required JoinSource<Object, WB> source,
    required NodeReader<B> read,
    required bool isOptional,
    required JoinFilter2<W, WB> on,
  }) {
    final first = joinSource;
    final conditions = <Condition>[];
    on(first.columns(alias: 't0', conditions: conditions), source.columns(alias: 't1', conditions: conditions));
    return JoinQuery2(
      plan: JoinPlan(
        owner: session.owner,
        sides: [
          JoinSide(tree: session.tree, isOptional: false),
          JoinSide(
            tree: TableTree.of(shape: source.shape, alias: 't1'),
            isOptional: isOptional,
            on: bothOf(
              condition: conditionOf(conditions),
              also: liveRowsOf(shape: source.shape, alias: 't1', clock: session.owner.lease.clock),
            ),
          ),
        ],
        condition: liveRowsOf(shape: shape, alias: TableSession.alias, clock: session.owner.lease.clock),
      ),
      first: first,
      second: source,
      readSecond: read,
    );
  }

  /// Writes [draft] as a new row, with its lists, and returns the row as
  /// stored, with the key the table gave it and the times it keeps.
  ///
  /// A related row the draft holds must already be stored: else the write
  /// is [Rejected] with [WriteConflict.foreignKey].
  ///
  /// ```dart
  /// final note = db.notes.insert(const NoteDraft(text: 'Buy milk')).orThrow();
  /// note.id; // the key the table gave it
  /// ```
  WriteResult<T> insert(D draft) => session.rows.insertDraft(draft);

  /// Writes [row], with its lists, replacing the row with the same key
  /// when there is one, and returns the row as stored.
  ///
  /// A row with a `@Version` replaces the stored row only when it holds its
  /// version, else the write is [Rejected] with [WriteConflict.stale].
  ///
  /// ```dart
  /// db.notes.save(note.copyWith(text: 'Buy oat milk'));
  /// ```
  WriteResult<T> save(T row) => session.rows.save([row]).map((rows) => rows.single);

  /// Writes every value of [row], and its lists, over the row with the
  /// same key, and returns how many rows changed, 1.
  ///
  /// When no row has that key, or the row is in the trash or expired, the
  /// write is [Rejected] with [WriteConflict.missing]: the model was
  /// deleted since it was read, so writing it would silently do nothing.
  /// Use [save] to write it whether it is stored or not.
  ///
  /// A model with a `@Version` is written only when nobody changed the row
  /// since it was read; else the write is [Rejected] with
  /// [WriteConflict.stale]. Its `@UpdatedAt` takes the time of the write.
  ///
  /// ```dart
  /// db.notes.update(note.copyWith(text: 'Buy oat milk')).orThrow();
  /// ```
  WriteResult<int> update(T row) => session.rows.update(row);

  /// The rows ranked by how well they match [text], for the generated
  /// `search` of a table with `@Searchable` fields.
  @internal
  SearchQuery<T, W> searchQuery(String text) =>
      SearchQuery.of(session: session, where: shape.where, search: shape.search!, text: text);

  /// The rows of this table, ready to be saved as a backup and given back
  /// to [importJson].
  TableExport exportJson() => exportTable(database: session.database, table: name);

  /// Merges the rows of [data] into this table by their key: a row of the
  /// same key is replaced, the others are kept.
  ///
  /// Returns how many rows it wrote, or why it refused them; a refused
  /// import changes nothing. The lists of the models are imported with the
  /// whole module, by `importJson` of the generated tables. A backup of
  /// another table is refused, even one of the same module.
  TransferResult importJson(TableExport data) {
    if (data.table != name) {
      return TransferRejected(
        problem: TransferProblem.table,
        detail: 'the backup holds the table ${data.table}, not $name',
      );
    }
    final result = importTables(
      database: session.database,
      tables: [data],
      replace: const {},
      rules: {name: shape.rules},
    );
    if (result is Transferred) {
      session.touched();
    }
    return result;
  }
}
