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

import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/field.dart';
import 'package:fiber_database/src/table/field/list_column.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/join/plan/join_plan.dart';
import 'package:fiber_database/src/table/join/plan/join_rows.dart';
import 'package:fiber_database/src/table/join/plan/join_side.dart';
import 'package:fiber_database/src/table/join/query/join_query3.dart';
import 'package:fiber_database/src/table/join/row/counted.dart';
import 'package:fiber_database/src/table/join/row/joined2.dart';
import 'package:fiber_database/src/table/join/source/join_source.dart';
import 'package:fiber_database/src/table/join/source/joinable.dart';
import 'package:fiber_database/src/table/query/order_term.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:meta/meta.dart';

/// Writes the conditions of a join of two tables, on the typed columns of
/// each one.
typedef JoinFilter2<A, B> = void Function(A first, B second);

/// Picks the column a join of two tables orders by.
typedef JoinPick2<A, B> = TableField<Object> Function(A first, B second);

/// Picks a list of related rows a join of two tables does not load.
typedef JoinListPick2<A, B> = ListColumn<Object, Object?> Function(A first, B second);

/// Two tables read side by side, built step by step like a query of one
/// table and run by [get], [first], [count], [exists], [stream] or
/// [countPerFirst].
///
/// Use it to read rows of two tables that relate by a column no field
/// declares as a relation. Each row is a [Joined2] of the two models, each
/// with its related rows and its lists. [B] is nullable for a `leftJoin`,
/// whose second model is null when no row of its table matched.
///
/// ```dart
/// final books = db.books
///     .join(
///       other: db.people,
///       on: (first, second) =>
///           first.editorId.eqColumn(second.id),
///     )
///     .where((first, second) =>
///         second.name.startsWith('A'))
///     .order(column: (first, second) => first.title)
///     .get();
/// ```
@immutable
final class JoinQuery2<A extends Object, WA extends Where<WA>, B extends Object?, WB extends Where<WB>> {
  final JoinPlan _plan;
  final JoinSource<A, WA> _first;
  final JoinSource<Object, WB> _second;
  final NodeReader<B> _readSecond;

  /// The join `plan` of `first` and `second`, whose model `readSecond`
  /// reads.
  @internal
  const JoinQuery2({required this._plan, required this._first, required this._second, required this._readSecond});

  JoinQuery2<A, WA, B, WB> _next(JoinPlan plan) =>
      JoinQuery2(plan: plan, first: _first, second: _second, readSecond: _readSecond);

  /// The rows that also meet every condition [filter] writes, on the
  /// columns of either table.
  ///
  /// Throws a `DatabaseEmptyFilterError` when [filter] writes none.
  JoinQuery2<A, WA, B, WB> where(JoinFilter2<WA, WB> filter) {
    final conditions = <Condition>[];
    filter(_first.columns(alias: 't0', conditions: conditions), _second.columns(alias: 't1', conditions: conditions));
    return _next(_plan.narrowedBy(conditionOf(conditions)));
  }

  /// The rows in the order of [column], of either table, the greatest
  /// first when [isDescending], after the columns already ordered by.
  JoinQuery2<A, WA, B, WB> order({required JoinPick2<WA, WB> column, bool isDescending = false}) {
    final picked = column(_first.columns(alias: 't0', conditions: []), _second.columns(alias: 't1', conditions: []));
    return _next(_plan.orderedBy(OrderTerm(column: picked.column, isDescending: isDescending)));
  }

  /// The rows of the first table that no row of the second one matched,
  /// for a `leftJoin`: their second model is null.
  ///
  /// ```dart
  /// final neverLent = db.books
  ///     .leftJoin(
  ///       other: db.loans,
  ///       on: (first, second) =>
  ///           first.isbn.eqColumn(second.isbn),
  ///     )
  ///     .withoutMatch()
  ///     .get();
  /// ```
  JoinQuery2<A, WA, B, WB> withoutMatch() =>
      _next(_plan.narrowedBy(NullCheck(column: _plan.sides[1].tree.key, isNull: true)));

  /// This join keeping [count] rows at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  JoinQuery2<A, WA, B, WB> limit(int count) => _next(_plan.limitedTo(RangeError.checkNotNegative(count, 'count')));

  /// This join skipping the first [count] rows.
  ///
  /// Throws a [RangeError] when [count] is negative.
  JoinQuery2<A, WA, B, WB> offset(int count) => _next(_plan.offsetBy(RangeError.checkNotNegative(count, 'count')));

  /// This join leaving the list [list] of each model empty rather than
  /// loading it.
  JoinQuery2<A, WA, B, WB> without(JoinListPick2<WA, WB> list) => _next(
    _plan.skipping(
      list(_first.columns(alias: 't0', conditions: []), _second.columns(alias: 't1', conditions: [])).list,
    ),
  );

  /// This join and a third table, whose rows meet every condition [on]
  /// writes.
  JoinQuery3<A, WA, B, WB, C, WC> join<C extends Object, WC extends Where<WC>>({
    required Joinable<C, WC> other,
    required JoinFilter3<WA, WB, WC> on,
  }) {
    final source = other.joinSource;
    return _joining(source: source, read: source.shape.read, isOptional: false, on: on);
  }

  /// This join and a third table, whose rows meet every condition [on]
  /// writes, or `null` for the rows that no row of that table matched.
  JoinQuery3<A, WA, B, WB, C?, WC> leftJoin<C extends Object, WC extends Where<WC>>({
    required Joinable<C, WC> other,
    required JoinFilter3<WA, WB, WC> on,
  }) {
    final source = other.joinSource;
    return _joining(
      source: source,
      read: optionalReader(shape: source.shape, alias: 't2'),
      isOptional: true,
      on: on,
    );
  }

  JoinQuery3<A, WA, B, WB, C, WC> _joining<C extends Object?, WC extends Where<WC>>({
    required JoinSource<Object, WC> source,
    required NodeReader<C> read,
    required bool isOptional,
    required JoinFilter3<WA, WB, WC> on,
  }) {
    final conditions = <Condition>[];
    on(
      _first.columns(alias: 't0', conditions: conditions),
      _second.columns(alias: 't1', conditions: conditions),
      source.columns(alias: 't2', conditions: conditions),
    );
    return JoinQuery3(
      plan: _plan.joining(
        JoinSide(
          tree: TableTree.of(shape: source.shape, alias: 't2'),
          isOptional: isOptional,
          on: bothOf(
            condition: conditionOf(conditions),
            also: liveRowsOf(shape: source.shape, alias: 't2', clock: _plan.owner.lease.clock),
          ),
        ),
      ),
      first: _first,
      second: _second,
      readSecond: _readSecond,
      third: source,
      readThird: read,
    );
  }

  /// The rows of this join.
  List<Joined2<A, B>> get() => _rows(_plan.read());

  /// The first row of this join, in its order, or `null`.
  Joined2<A, B>? first() => _rows(_plan.read(1)).firstOrNull;

  /// How many rows this join reads.
  int count() => _plan.count();

  /// Whether this join reads at least one row.
  bool exists() => _plan.exists();

  /// The rows of this join now, then again after each write of its
  /// tables, as `Query.stream` does.
  Stream<List<Joined2<A, B>>> stream({bool isDistinct = true}) => _plan.follow(read: get, isDistinct: isDistinct);

  /// Each model of the first table this join reads, once, with the number
  /// of rows of the second table it matched: 0 for a `leftJoin` that found
  /// none.
  ///
  /// ```dart
  /// final booksPerEditor = db.people
  ///     .leftJoin(
  ///       other: db.books,
  ///       on: (first, second) =>
  ///           second.editorId.eqColumn(first.id),
  ///     )
  ///     .countPerFirst();
  /// ```
  List<Counted<A>> countPerFirst() {
    final read = _plan.readCounts();
    final width = _plan.sides.first.tree.width;
    return read.rows
        .map((row) => Counted(value: _first.shape.read(RowValues(row), 0, read.loaded), count: row[width]! as int))
        .toList();
  }

  List<Joined2<A, B>> _rows(JoinRows read) {
    final bases = _plan.bases;
    return read.rows
        .map(
          (row) => Joined2(
            first: _first.shape.read(RowValues(row), bases[0], read.loaded),
            second: _readSecond(RowValues(row), bases[1], read.loaded),
          ),
        )
        .toList();
  }
}
