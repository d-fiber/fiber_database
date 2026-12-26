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
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/field.dart';
import 'package:fiber_database/src/table/field/list_column.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/query/aggregate/grouped_query.dart';
import 'package:fiber_database/src/table/query/list_selection.dart';
import 'package:fiber_database/src/table/query/order_term.dart';
import 'package:fiber_database/src/table/query/page/table_cursor.dart';
import 'package:fiber_database/src/table/query/page/table_page.dart';
import 'package:fiber_database/src/table/query/page/table_page_request.dart';
import 'package:fiber_database/src/table/query/query_state.dart';
import 'package:fiber_database/src/table/query/select/select_query.dart';
import 'package:fiber_database/src/table/query/select/selected2.dart';
import 'package:fiber_database/src/table/query/select/selected3.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/relation/including_query.dart';
import 'package:fiber_database/src/table/relation/reverse_link.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/table_session.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/trash_cascade.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// Picks the column a query orders by from the typed columns.
typedef ColumnPick<W extends Where<W>> = TableField<W> Function(W o);

/// Picks a column of values of [V] from the typed columns, for a
/// projection or a group.
typedef ValuePick<W extends Where<W>, V> = Field<W, V> Function(W o);

/// Picks a column whose values have an order, for an aggregate.
typedef OrderedPick<W extends Where<W>, V> = OrderedField<W, V> Function(W o);

/// Picks the reverse relation whose rows a query loads with each row.
typedef IncludePick<W extends Where<W>, I extends Object> = ReverseLink<I> Function(W o);

/// A query of a table, built step by step and run by [get], [one],
/// [first], [count], [exists] or [stream].
///
/// Use it to read the rows a screen needs with typed columns instead of
/// SQL: a column that does not exist or a value of the wrong type does not
/// compile. Each step returns a new query and leaves this one as it is, so
/// a query can be kept and run again.
///
/// ```dart
/// final recent = db.notes
///     .where((o) => o.text.contains('dart'))
///     .order(column: (o) => o.pinnedAt, isDescending: true)
///     .limit(20)
///     .get();
/// ```
///
/// A query also updates and deletes the rows it reads with `update` and
/// [delete]: `db.notes.all.delete()` empties the table. It reads chosen
/// columns with [select], totals with [sum], [avg], [min] and [max],
/// groups with [groupBy], and each row with its related rows with
/// [including].
///
/// Every query is a [ListSelection]; [ListSelection.of] makes one whose
/// [delete] throws when the table refuses it, for a DAO to hand out.
@immutable
sealed class QueryBase<T extends Object, W extends Where<W>, U extends Updates<U>, Q extends QueryBase<T, W, U, Q>>
    extends ListSelection<T> {
  final TableSession<T, Object, W, U, Object> _session;
  final QueryState _state;

  const QueryBase._({required this._session, required this._state});

  Q _next(QueryState state);

  /// The table of this query, for the readers that build on it.
  @internal
  TableSession<T, Object, W, U, Object> get session => _session;

  /// This query keeping [count] rows at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  Q limit(int count) => _next(_state.limitedTo(RangeError.checkNotNegative(count, 'count')));

  /// This query skipping the first [count] rows.
  ///
  /// Throws a [RangeError] when [count] is negative.
  Q offset(int count) => _next(_state.offsetBy(RangeError.checkNotNegative(count, 'count')));

  /// This query leaving the list [list] of each model empty rather than
  /// loading it, for a screen that does not show it.
  ///
  /// ```dart
  /// final titles = db.books.all.without((b) => b.tags).get();
  /// ```
  Q without(ListPick<W> list) => _next(_state.skipping(list(_columns()).list));

  /// The rows of this query, as models, with their related rows and their
  /// lists.
  @override
  List<T> get() => _read(_select());

  /// The one row of this query, or `null` when there is none.
  ///
  /// Throws a [DatabaseManyRowsError] when several rows match: the
  /// condition does not name one row as it was meant to.
  T? one() {
    final rows = _read(_select(_state.limitedToAtMost(2)));
    if (rows.length > 1) {
      throw DatabaseManyRowsError(_session.shape.name);
    }
    return rows.firstOrNull;
  }

  /// The first row of this query, in its order, or `null` when there is
  /// none.
  T? first() => _read(_select(_state.limitedToAtMost(1))).firstOrNull;

  /// How many rows this query reads.
  @override
  int count() {
    final statement = SqlStatement()..write('SELECT count(*) FROM ');
    if (_state.isNarrowed) {
      statement.write('(');
      writeRows(statement: statement, state: _state, columns: _one);
      statement.write(')');
    } else {
      _session.tree.writeFrom(statement);
      _writeWhere(statement: statement, state: _state);
    }
    return _session.readValue(statement)! as int;
  }

  /// Whether this query reads at least one row.
  @override
  bool exists() {
    final statement = SqlStatement()..write('SELECT EXISTS (');
    writeRows(statement: statement, state: _state.limitedToAtMost(1), columns: _one);
    statement.write(')');
    return _session.readValue(statement) == 1;
  }

  /// The rows of this query now, then again after each write: use it for
  /// a screen that shows them and must follow the writes. Use [get] for
  /// the rows once.
  ///
  /// ```dart
  /// final query = db.notes.order(column: (o) => o.id);
  /// render(query.get());           // the rows now, to build at once
  /// query.stream().listen(render); // the rows now, then after each write
  /// ```
  ///
  /// The rows are read again after a write of this table, or of the tables
  /// of its related rows and lists, made through the typed tables; a write
  /// in a `transaction()` is seen once it commits, and a write rolled back
  /// is not seen. The writes of one run of the event loop lead to a single
  /// read. A write made with SQL written by hand is not seen. Each listener
  /// gets its own reads, starting with the rows at the time it listens. The
  /// stream ends when the database closes, and after a
  /// `NotInitializedError` once the tables are disposed.
  ///
  /// It emits only when the rows really changed: a write that leaves the
  /// values of the rows as they were, such as an update writing the same
  /// title, emits nothing, so the screen does not build again for nothing.
  /// The values the database returns are compared, so the models need no
  /// `==` for it. Pass `isDistinct: false` to get the rows after every write.
  @override
  Stream<List<T>> stream({bool isDistinct = true}) => _session.follow(read: get, isDistinct: isDistinct);

  /// Deletes every row of this query, and returns how many.
  ///
  /// On a table with soft delete, the rows are kept aside rather than
  /// deleted, unless this query reads `trashed`, whose rows it deletes for
  /// good. A row that another row relates to is kept, and the delete is
  /// [Rejected] with `WriteConflict.foreignKey`, unless the `onDelete` of
  /// the relation says otherwise.
  ///
  /// ```dart
  /// db.notes.where((o) => o.text.isEmpty()).delete();
  /// db.notes.all.delete(); // every row
  /// ```
  @override
  WriteResult<int> delete();

  /// The value of the column [column] of each row of this query, in its
  /// order.
  ///
  /// ```dart
  /// final titles = db.books.order(column: (b) => b.title).select((b) => b.title).get();
  /// ```
  SelectQuery<V> select<V>(ValuePick<W, V> column) {
    final field = column(_columns());
    return SelectQuery(
      session: _session,
      write: (statement, limit) => writeRows(
        statement: statement,
        state: limit == null ? _state : _state.limitedToAtMost(limit),
        columns: (statement) => statement.writeColumn(field.column),
      ),
      read: (row) => field.decode(RowValues(row)),
    );
  }

  /// The values of the columns [first] and [second] of each row of this
  /// query, side by side.
  SelectQuery<Selected2<A, B>> select2<A, B>({required ValuePick<W, A> first, required ValuePick<W, B> second}) {
    final columns = _columns();
    final a = first(columns);
    final b = second(columns);
    return SelectQuery(
      session: _session,
      write: (statement, limit) => writeRows(
        statement: statement,
        state: limit == null ? _state : _state.limitedToAtMost(limit),
        columns: (statement) => statement
          ..writeColumn(a.column)
          ..write(', ')
          ..writeColumn(b.column),
      ),
      read: (row) => Selected2(first: a.decode(RowValues([row[0]])), second: b.decode(RowValues([row[1]]))),
    );
  }

  /// The values of the columns [first], [second] and [third] of each row
  /// of this query, side by side.
  SelectQuery<Selected3<A, B, C>> select3<A, B, C>({
    required ValuePick<W, A> first,
    required ValuePick<W, B> second,
    required ValuePick<W, C> third,
  }) {
    final columns = _columns();
    final a = first(columns);
    final b = second(columns);
    final c = third(columns);
    return SelectQuery(
      session: _session,
      write: (statement, limit) => writeRows(
        statement: statement,
        state: limit == null ? _state : _state.limitedToAtMost(limit),
        columns: (statement) => statement
          ..writeColumn(a.column)
          ..write(', ')
          ..writeColumn(b.column)
          ..write(', ')
          ..writeColumn(c.column),
      ),
      read: (row) => Selected3(
        first: a.decode(RowValues([row[0]])),
        second: b.decode(RowValues([row[1]])),
        third: c.decode(RowValues([row[2]])),
      ),
    );
  }

  /// The sum of the numbers of [column] in the rows of this query, 0 when
  /// it reads none, its nulls left out.
  ///
  /// The sum of an `int` column is exact, past 2^53 too; one past the
  /// largest `int` throws a [DatabaseSumOverflowError] rather than answer a
  /// wrong number.
  N sum<N extends num>(OrderedPick<W, N?> column) =>
      _sumOf(_aggregate(function: 'sum', column: column(_columns()).column) as num? ?? 0);

  /// The mean of the numbers of [column] in the rows of this query, its
  /// nulls left out, or `null` when it reads none.
  double? avg(OrderedPick<W, num?> column) => _aggregate(function: 'avg', column: column(_columns()).column) as double?;

  /// The smallest value of [column] in the rows of this query, or `null`
  /// when it reads none, its nulls left out.
  V? min<V extends Object>(OrderedPick<W, V?> column) {
    final field = column(_columns());
    return switch (_aggregate(function: 'min', column: field.column)) {
      null => null,
      final value => field.decode(RowValues([value])),
    };
  }

  /// The greatest value of [column] in the rows of this query, or `null`
  /// when it reads none, its nulls left out.
  V? max<V extends Object>(OrderedPick<W, V?> column) {
    final field = column(_columns());
    return switch (_aggregate(function: 'max', column: field.column)) {
      null => null,
      final value => field.decode(RowValues([value])),
    };
  }

  /// The rows of this query in groups of the same value of [key], each
  /// group counted, summed or measured by the aggregate that follows.
  ///
  /// ```dart
  /// final perAuthor = db.books.groupBy((b) => b.author.id).count().get();
  /// ```
  GroupedQuery<W, K> groupBy<K>(ValuePick<W, K> key) {
    final columns = _columns();
    return GroupedQuery(
      session: _session,
      columns: columns,
      key: key(columns),
      write: (statement, columns) => writeRows(statement: statement, state: _state, columns: columns),
    );
  }

  /// Each row of this query with the rows of the reverse relation [link]
  /// that relate to it, such as an author with their books.
  ///
  /// ```dart
  /// final authors = db.authors.all.including((a) => a.books).get();
  /// for (final Included(:value, :items) in authors) {
  ///   print('${value.name}: ${items.length} books');
  /// }
  /// ```
  IncludingQuery<T, I> including<I extends Object>(IncludePick<W, I> link) => IncludingQuery(
    session: _session,
    reverse: link(_columns()).reverse,
    read: get,
    readFirst: (count) => _read(_select(_state.limitedToAtMost(count))),
  );

  Object? _aggregate({required String function, required ColumnRef column}) {
    final statement = SqlStatement()..write('SELECT $function(value) FROM (');
    writeRows(
      statement: statement,
      state: _state,
      columns: (statement) => statement
        ..writeColumn(column)
        ..write(' AS value'),
    );
    statement.write(')');
    return _session.readValue(statement);
  }

  static N _sumOf<N extends num>(num value) {
    if (0 is N && 0.0 is! N) return value.toInt() as N;
    return value is N ? value : value.toDouble() as N;
  }

  List<T> _read(SqlStatement statement) => _session.read(statement: statement, skipped: _state.skipped);

  /// A new set of the typed columns of the table, bound to the query.
  W _columns() {
    final columns = _session.shape.where(TableSession.alias);
    columns.scope.bind(root: columns, conditions: [], clock: _session.owner.lease.clock);
    return columns;
  }

  QueryState _filtered(Filter<W> filter) {
    final columns = _columns();
    filter(columns);
    final conditions = columns.scope.conditions;
    if (conditions.isEmpty) {
      throw DatabaseEmptyFilterError();
    }
    return _state.narrowedBy(conditions.length == 1 ? conditions.single : Conjunction(conditions));
  }

  QueryState _ordering({required ColumnPick<W> column, required bool isDescending}) =>
      _state.orderedBy(OrderTerm(column: column(_columns()).column, isDescending: isDescending));

  SqlStatement _select([QueryState? state]) {
    final statement = SqlStatement();
    writeRows(statement: statement, state: state ?? _state);
    return statement;
  }

  /// Writes the query of the rows of [state], with every column or the
  /// ones [columns] writes, narrowed by [also] when given.
  @internal
  void writeRows({
    required SqlStatement statement,
    required QueryState state,
    void Function(SqlStatement statement)? columns,
    Condition? also,
  }) {
    if (columns == null) {
      statement.write(_session.selectRowsText);
    } else {
      statement.write('SELECT ');
      columns(statement);
      statement.write(' FROM ');
      _session.tree.writeFrom(statement);
    }
    _writeWhere(statement: statement, state: state, also: also);
    for (var index = 0; index < state.order.length; index++) {
      final term = state.order[index];
      statement
        ..write(index == 0 ? ' ORDER BY ' : ', ')
        ..writeColumn(term.column)
        ..write(term.isDescending ? ' DESC' : ' ASC');
    }
    if (state.isNarrowed) {
      statement
        ..write(' LIMIT ')
        ..writeParameter(state.limit ?? -1);
    }
    if (state.offset case final offset?) {
      statement
        ..write(' OFFSET ')
        ..writeParameter(offset);
    }
  }

  static void _one(SqlStatement statement) => statement.write('1');

  void _writeWhere({required SqlStatement statement, required QueryState state, Condition? also}) {
    final condition = bothOf(
      condition: bothOf(condition: _session.visibility(state.scope), also: state.condition),
      also: also,
    );
    if (condition != null) {
      statement.write(' WHERE ');
      condition.writeTo(statement);
    }
  }
}

/// The [update] and [delete] of a query, which write only the rows it
/// reads, limit and offset included.
base mixin _Writes<T extends Object, W extends Where<W>, U extends Updates<U>, Q extends QueryBase<T, W, U, Q>>
    on QueryBase<T, W, U, Q> {
  /// Sets the values [values] writes on every row of this query, and
  /// returns how many rows changed.
  ///
  /// The `@UpdatedAt` of the rows takes the time of the write, and their
  /// `@Version` is incremented. A value that breaks a rule of its field is
  /// [Rejected] with `WriteConflict.invalid`.
  ///
  /// ```dart
  /// db.notes.where((o) => o.folder.id.eq(id)).update((o) => o.folder(null));
  /// ```
  ///
  /// Throws a [DatabaseEmptyUpdateError] when [values] sets nothing.
  WriteResult<int> update(UpdateValues<U> values) {
    final shape = _session.shape;
    final updates = values(shape.updates());
    if (updates.isEmpty) {
      throw DatabaseEmptyUpdateError(shape.name);
    }
    if (_session.plan.checkUpdates(updates) case final violation?) {
      return Rejected(table: shape.name, conflict: WriteConflict.invalid, violation: violation);
    }
    _session.maintain();
    final statement = SqlStatement()
      ..write('UPDATE ')
      ..writeIdentifier(shape.name);
    _writeAlias(statement);
    statement.write(' SET ');
    var isFirst = true;
    void start(String column) {
      statement
        ..write(isFirst ? '' : ', ')
        ..writeIdentifier(column)
        ..write(' = ');
      isFirst = false;
    }

    final assigned = updates.assigned;
    for (var index = 0; index < assigned.length; index++) {
      start(assigned[index]);
      statement.writeParameter(updates.assignedValues[index]);
    }
    if (shape.updatedAt case final column?) {
      start(column);
      statement.writeParameter(_session.owner.now().microsecondsSinceEpoch);
    }
    final added = updates.added;
    for (var index = 0; index < added.length; index++) {
      start(added[index]);
      statement
        ..writeIdentifier(added[index])
        ..write(' + ')
        ..writeParameter(updates.deltas[index]);
    }
    if (shape.version case final version?) {
      start(version);
      statement
        ..writeIdentifier(version)
        ..write(' + 1');
    }
    _writeTarget(statement);
    final checked = _session.plan.ruledColumnsOf(added);
    if (checked.isNotEmpty) {
      statement
        ..write(' RETURNING ')
        ..writeIdentifiers(checked);
    }
    return _session.capture(
      write: () => _session.checkedWrite(
        checked: checked,
        execute: () => _session.run(statement),
        select: () => _session.readRows(statement),
      ),
      changed: _changedAny,
    );
  }

  @override
  WriteResult<int> delete() {
    final shape = _session.shape;
    _session.maintain();
    final statement = SqlStatement();
    final isSoft = shape.isSoftDelete && _state.scope == RowScope.live;
    final cascade = TrashCascade.of(_session.database);
    final stamp = isSoft ? cascade.stamp(table: shape.name, now: _session.owner.now().microsecondsSinceEpoch) : 0;
    if (isSoft) {
      statement
        ..write('UPDATE ')
        ..writeIdentifier(shape.name);
      _writeAlias(statement);
      statement
        ..write(' SET ')
        ..writeIdentifier(NodeShape.deletedColumn)
        ..write(' = ')
        ..writeParameter(stamp);
    } else {
      statement
        ..write('DELETE FROM ')
        ..writeIdentifier(shape.name);
      _writeAlias(statement);
    }
    _writeTarget(statement);
    if (isSoft && cascade.hasChildren(shape.name)) {
      return _session.capture(
        write: () => _session.owner.transaction(() {
          final count = _session.run(statement);
          if (count > 0) cascade.trash(table: shape.name, stamp: stamp);
          return count;
        }),
        changed: _changedAny,
      );
    }
    return _session.capture(write: () => _session.run(statement), changed: _changedAny, isDeleting: !isSoft);
  }

  /// Whether a write can use the conditions of this query as they are.
  bool get _isDirect =>
      !_state.isNarrowed && _state.order.isEmpty && (_state.condition?.aliases.every(_isRoot) ?? true);

  static bool _isRoot(String alias) => alias == TableSession.alias;

  void _writeAlias(SqlStatement statement) {
    if (_isDirect) {
      statement
        ..write(' AS ')
        ..writeIdentifier(TableSession.alias);
    }
  }

  void _writeTarget(SqlStatement statement) {
    if (_isDirect) {
      _writeWhere(statement: statement, state: _state);
      return;
    }
    final identity = _session.shape.rowColumns;
    statement.write(' WHERE ');
    _writeRowIdentity(statement: statement, columns: identity, alias: null);
    statement.write(' IN (');
    writeRows(
      statement: statement,
      state: _state,
      columns: (statement) => _writeRowIdentity(statement: statement, columns: identity, alias: TableSession.alias),
    );
    statement.write(')');
  }

  static void _writeRowIdentity({
    required SqlStatement statement,
    required List<String> columns,
    required String? alias,
  }) {
    final isSeveral = columns.length > 1;
    if (isSeveral && alias == null) {
      statement.write('(');
    }
    for (var index = 0; index < columns.length; index++) {
      statement.write(index == 0 ? '' : ', ');
      if (alias == null) {
        statement.writeIdentifier(columns[index]);
      } else {
        statement.writeColumn(ColumnRef(alias: alias, name: columns[index]));
      }
    }
    if (isSeveral && alias == null) {
      statement.write(')');
    }
  }

  static bool _changedAny(int count) => count > 0;
}

/// The [page] reads of a query without order.
base mixin _Pages<T extends Object, W extends Where<W>, U extends Updates<U>, Q extends QueryBase<T, W, U, Q>>
    on QueryBase<T, W, U, Q> {
  /// The page [request] asks for: the rows after its cursor, in the order
  /// they were inserted, at most its size.
  ///
  /// Use it for a long list loaded as the user scrolls. A row written or
  /// deleted between two pages neither repeats a row nor skips one.
  ///
  /// Throws a [DatabaseWithoutRowIdError] on a table declared with
  /// `@Table(isWithoutRowId: true)`, an [ArgumentError] when the size of
  /// [request] is 0 or less, and a [StateError] when this query has a limit
  /// or an offset, which the size and the cursor of [request] replace.
  ///
  /// ```dart
  /// TablePageRequest? request = const TablePageRequest(size: 50);
  /// while (request != null) {
  ///   final page = db.notes.all.page(request);
  ///   show(page.items);
  ///   request = page.next;
  /// }
  /// ```
  TablePage<T> page(TablePageRequest request) {
    request.checkSize();
    if (_state.isNarrowed) {
      throw StateError('A page reads by the size and the cursor of its request: drop the limit and the offset.');
    }
    if (_session.shape.isWithoutRowId) {
      throw DatabaseWithoutRowIdError(_session.shape.name);
    }
    const rowid = ColumnRef(alias: TableSession.alias, name: 'rowid');
    final state = QueryState(
      condition: _state.condition,
      limit: request.size + 1,
      skipped: _state.skipped,
      scope: _state.scope,
    ).orderedBy(const OrderTerm(column: rowid, isDescending: false));
    final statement = SqlStatement();
    writeRows(
      statement: statement,
      state: state,
      columns: (statement) {
        _session.tree.writeColumns(statement);
        statement
          ..write(', ')
          ..writeColumn(rowid);
      },
      also: switch (request.after) {
        final after? => Comparison(column: rowid, comparator: ComparisonOperator.greater, value: after.rowid),
        null => null,
      },
    );
    final ids = <int>[];
    final width = _session.tree.width;
    final rows = _session.read(
      statement: statement,
      skipped: _state.skipped,
      raw: (raw) => ids.addAll(raw.map((row) => row[width]! as int).toList()),
    );
    final isMoreAvailable = rows.length > request.size;
    final items = isMoreAvailable ? rows.sublist(0, request.size) : rows;
    return TablePage(
      items: items,
      next: isMoreAvailable ? TablePageRequest(size: request.size, after: TableCursor(ids[request.size - 1])) : null,
    );
  }
}

/// Every row of a table: the start of a query, reached by `db.notes.all`.
///
/// Besides the reads and writes of every query, it saves and inserts
/// several rows at once with [save] and [insert].
///
/// [D] is what an insert takes: the model itself, or the generated draft
/// without key when the table gives the key.
final class Query<T extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    extends QueryBase<T, W, U, Query<T, W, U, D>>
    with _Writes<T, W, U, Query<T, W, U, D>>, _Pages<T, W, U, Query<T, W, U, D>> {
  /// Every row of the table of [session].
  @internal
  Query(TableSession<T, Object, W, U, Object> session) : super._(session: session, state: const QueryState());

  const Query._({required super.session, required super.state}) : super._();

  @override
  Query<T, W, U, D> _next(QueryState state) => Query._(session: _session, state: state);

  /// The rows that meet every condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  FilteredQuery<T, W, U> where(Filter<W> filter) => FilteredQuery._(session: _session, state: _filtered(filter));

  /// The rows in the order of [column], the greatest first when
  /// [isDescending], after the columns already ordered by.
  SortedQuery<T, W, U> order({required ColumnPick<W> column, bool isDescending = false}) => SortedQuery._(
    session: _session,
    state: _ordering(column: column, isDescending: isDescending),
  );

  /// Writes [rows], with their lists, each one replacing the row with the
  /// same key when there is one, all or none, and returns the rows as
  /// stored, in order.
  ///
  /// A row with a `@Version` replaces the stored row only when it holds its
  /// version, else the write is [Rejected] with `WriteConflict.stale`.
  ///
  /// ```dart
  /// db.notes.all.save(fromServer);
  /// ```
  WriteResult<List<T>> save(List<T> rows) => _session.rows.save(rows);

  /// Writes [drafts] as new rows, with their lists, all or none, and
  /// returns the rows as stored, in order, with the keys the table gave
  /// them.
  ///
  /// ```dart
  /// db.notes.all.insert(const [NoteDraft(text: 'Buy milk'), NoteDraft(text: 'Call Ann')]);
  /// ```
  WriteResult<List<T>> insert(List<D> drafts) => _session.rows.insert(drafts);

  /// The rows that meet [condition], as a filtered query.
  @internal
  FilteredQuery<T, W, U> narrowed(Condition condition) =>
      FilteredQuery._(session: _session, state: _state.narrowedBy(condition));

  /// The rows of [scope], as a filtered query: none when [isSoft] is
  /// `false` and [scope] is [RowScope.trashed].
  @internal
  FilteredQuery<T, W, U> inScope({required RowScope scope, required bool isSoft}) {
    final state = _state.scoped(scope);
    return FilteredQuery._(
      session: _session,
      state: isSoft || scope == RowScope.live ? state : state.narrowedBy(const MatchesNothing()),
    );
  }
}

/// The rows of a table that meet a condition.
final class FilteredQuery<T extends Object, W extends Where<W>, U extends Updates<U>>
    extends QueryBase<T, W, U, FilteredQuery<T, W, U>>
    with _Writes<T, W, U, FilteredQuery<T, W, U>>, _Pages<T, W, U, FilteredQuery<T, W, U>> {
  const FilteredQuery._({required super.session, required super.state}) : super._();

  @override
  FilteredQuery<T, W, U> _next(QueryState state) => FilteredQuery._(session: _session, state: state);

  /// The rows that also meet every condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  FilteredQuery<T, W, U> where(Filter<W> filter) => _next(_filtered(filter));

  /// The rows in the order of [column], the greatest first when
  /// [isDescending].
  FilteredSortedQuery<T, W, U> order({required ColumnPick<W> column, bool isDescending = false}) =>
      FilteredSortedQuery._(
        session: _session,
        state: _ordering(column: column, isDescending: isDescending),
      );
}

/// Every row of a table, in an order.
final class SortedQuery<T extends Object, W extends Where<W>, U extends Updates<U>>
    extends QueryBase<T, W, U, SortedQuery<T, W, U>>
    with _Writes<T, W, U, SortedQuery<T, W, U>> {
  const SortedQuery._({required super.session, required super.state}) : super._();

  @override
  SortedQuery<T, W, U> _next(QueryState state) => SortedQuery._(session: _session, state: state);

  /// The rows that meet every condition [filter] writes, in this order.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  FilteredSortedQuery<T, W, U> where(Filter<W> filter) =>
      FilteredSortedQuery._(session: _session, state: _filtered(filter));

  /// The rows also in the order of [column], for the rows equal in the
  /// columns before it.
  SortedQuery<T, W, U> order({required ColumnPick<W> column, bool isDescending = false}) =>
      _next(_ordering(column: column, isDescending: isDescending));
}

/// The rows of a table that meet a condition, in an order.
final class FilteredSortedQuery<T extends Object, W extends Where<W>, U extends Updates<U>>
    extends QueryBase<T, W, U, FilteredSortedQuery<T, W, U>>
    with _Writes<T, W, U, FilteredSortedQuery<T, W, U>> {
  const FilteredSortedQuery._({required super.session, required super.state}) : super._();

  @override
  FilteredSortedQuery<T, W, U> _next(QueryState state) => FilteredSortedQuery._(session: _session, state: state);

  /// The rows that also meet every condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  FilteredSortedQuery<T, W, U> where(Filter<W> filter) => _next(_filtered(filter));

  /// The rows also in the order of [column].
  FilteredSortedQuery<T, W, U> order({required ColumnPick<W> column, bool isDescending = false}) =>
      _next(_ordering(column: column, isDescending: isDescending));
}
