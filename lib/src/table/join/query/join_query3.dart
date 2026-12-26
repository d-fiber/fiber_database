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
import 'package:fiber_database/src/table/join/row/joined3.dart';
import 'package:fiber_database/src/table/join/source/join_source.dart';
import 'package:fiber_database/src/table/query/order_term.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:meta/meta.dart';

/// Writes the conditions of a join of three tables, on the typed columns of
/// each one.
typedef JoinFilter3<A, B, C> = void Function(A first, B second, C third);

/// Picks the column a join of three tables orders by.
typedef JoinPick3<A, B, C> = TableField<Object> Function(A first, B second, C third);

/// Picks a list of related rows a join of three tables does not load.
typedef JoinListPick3<A, B, C> = ListColumn<Object, Object?> Function(A first, B second, C third);

/// Three tables read side by side, made by a `join` or a `leftJoin` of a
/// join of two, and run by [get], [first], [count], [exists] or [stream].
///
/// Each row is a [Joined3] of the three models; [B] and [C] are nullable
/// for a table joined with `leftJoin`.
///
/// ```dart
/// final rows = db.books
///     .join(
///       other: db.people,
///       on: (first, second) =>
///           first.editorId.eqColumn(second.id),
///     )
///     .leftJoin(
///       other: db.cities,
///       on: (first, second, third) =>
///           second.cityId.eqColumn(third.id),
///     )
///     .get();
/// ```
@immutable
final class JoinQuery3<
  A extends Object,
  WA extends Where<WA>,
  B extends Object?,
  WB extends Where<WB>,
  C extends Object?,
  WC extends Where<WC>
> {
  final JoinPlan _plan;
  final JoinSource<A, WA> _first;
  final JoinSource<Object, WB> _second;
  final NodeReader<B> _readSecond;
  final JoinSource<Object, WC> _third;
  final NodeReader<C> _readThird;

  /// The join `plan` of `first`, `second` and `third`, whose models
  /// `readSecond` and `readThird` read.
  @internal
  const JoinQuery3({
    required this._plan,
    required this._first,
    required this._second,
    required this._readSecond,
    required this._third,
    required this._readThird,
  });

  JoinQuery3<A, WA, B, WB, C, WC> _next(JoinPlan plan) => JoinQuery3(
    plan: plan,
    first: _first,
    second: _second,
    readSecond: _readSecond,
    third: _third,
    readThird: _readThird,
  );

  T _pick<T>(T Function(WA first, WB second, WC third) pick) {
    final conditions = <Condition>[];
    return pick(
      _first.columns(alias: 't0', conditions: conditions),
      _second.columns(alias: 't1', conditions: conditions),
      _third.columns(alias: 't2', conditions: conditions),
    );
  }

  /// The rows that also meet every condition [filter] writes, on the
  /// columns of any of the three tables.
  ///
  /// Throws a `DatabaseEmptyFilterError` when [filter] writes none.
  JoinQuery3<A, WA, B, WB, C, WC> where(JoinFilter3<WA, WB, WC> filter) {
    final conditions = <Condition>[];
    filter(
      _first.columns(alias: 't0', conditions: conditions),
      _second.columns(alias: 't1', conditions: conditions),
      _third.columns(alias: 't2', conditions: conditions),
    );
    return _next(_plan.narrowedBy(conditionOf(conditions)));
  }

  /// The rows in the order of [column], of any of the three tables, the
  /// greatest first when [isDescending], after the columns already ordered
  /// by.
  JoinQuery3<A, WA, B, WB, C, WC> order({required JoinPick3<WA, WB, WC> column, bool isDescending = false}) =>
      _next(_plan.orderedBy(OrderTerm(column: _pick(column).column, isDescending: isDescending)));

  /// This join keeping [count] rows at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  JoinQuery3<A, WA, B, WB, C, WC> limit(int count) =>
      _next(_plan.limitedTo(RangeError.checkNotNegative(count, 'count')));

  /// This join skipping the first [count] rows.
  ///
  /// Throws a [RangeError] when [count] is negative.
  JoinQuery3<A, WA, B, WB, C, WC> offset(int count) =>
      _next(_plan.offsetBy(RangeError.checkNotNegative(count, 'count')));

  /// This join leaving the list [list] of each model empty rather than
  /// loading it.
  JoinQuery3<A, WA, B, WB, C, WC> without(JoinListPick3<WA, WB, WC> list) => _next(_plan.skipping(_pick(list).list));

  /// The rows of this join.
  List<Joined3<A, B, C>> get() => _rows(_plan.read());

  /// The first row of this join, in its order, or `null`.
  Joined3<A, B, C>? first() => _rows(_plan.read(1)).firstOrNull;

  /// How many rows this join reads.
  int count() => _plan.count();

  /// Whether this join reads at least one row.
  bool exists() => _plan.exists();

  /// The rows of this join now, then again after each write of its
  /// tables, as `Query.stream` does.
  Stream<List<Joined3<A, B, C>>> stream({bool isDistinct = true}) => _plan.follow(read: get, isDistinct: isDistinct);

  List<Joined3<A, B, C>> _rows(JoinRows read) {
    final bases = _plan.bases;
    return read.rows
        .map(
          (row) => Joined3(
            first: _first.shape.read(RowValues(row), bases[0], read.loaded),
            second: _readSecond(RowValues(row), bases[1], read.loaded),
            third: _readThird(RowValues(row), bases[2], read.loaded),
          ),
        )
        .toList();
  }
}
