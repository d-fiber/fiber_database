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
import 'package:fiber_database/src/table/change/followed_rows.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/query/order_term.dart';
import 'package:fiber_database/src/table/query/query.dart';
import 'package:fiber_database/src/table/read/loaded.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/view/view_shape.dart';
import 'package:meta/meta.dart';

/// A query of a view, built step by step and run by [get], [first],
/// [count], [exists] or [stream].
@immutable
final class ViewQuery<T extends Object, W extends Where<W>> {
  static const String _alias = 't0';
  final ModuleDatabase _owner;
  final ViewShape<T, W> _shape;
  final Condition? _condition;
  final List<OrderTerm> _order;
  final int? _limit;
  final int? _offset;

  /// Every row of the view of [shape], read through [owner].
  @internal
  const ViewQuery({required ModuleDatabase owner, required ViewShape<T, W> shape}) : this._(owner: owner, shape: shape);

  const ViewQuery._({
    required this._owner,
    required this._shape,
    this._condition,
    this._order = const [],
    this._limit,
    this._offset,
  });

  ViewQuery<T, W> _copy({Condition? condition, List<OrderTerm>? order, int? limit, int? offset}) => ViewQuery._(
    owner: _owner,
    shape: _shape,
    condition: condition ?? _condition,
    order: order ?? _order,
    limit: limit ?? _limit,
    offset: offset ?? _offset,
  );

  W _columns() {
    final columns = _shape.where(_alias);
    columns.scope.bind(root: columns, conditions: [], clock: _owner.lease.clock);
    return columns;
  }

  /// The rows that also meet every condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  ViewQuery<T, W> where(Filter<W> filter) {
    final columns = _columns();
    filter(columns);
    final conditions = columns.scope.conditions;
    if (conditions.isEmpty) {
      throw DatabaseEmptyFilterError();
    }
    final also = conditions.length == 1 ? conditions.single : Conjunction(conditions);
    return _copy(
      condition: switch (_condition) {
        final current? => current & also,
        null => also,
      },
    );
  }

  /// The rows also in the order of [column], the greatest first when
  /// [isDescending].
  ViewQuery<T, W> order({required ColumnPick<W> column, bool isDescending = false}) => _copy(
    order: [
      ..._order,
      OrderTerm(column: column(_columns()).column, isDescending: isDescending),
    ],
  );

  /// This query keeping [count] rows at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  ViewQuery<T, W> limit(int count) => _copy(limit: RangeError.checkNotNegative(count, 'count'));

  /// This query skipping the first [count] rows.
  ///
  /// Throws a [RangeError] when [count] is negative.
  ViewQuery<T, W> offset(int count) => _copy(offset: RangeError.checkNotNegative(count, 'count'));

  /// The rows of this query.
  List<T> get() => _rows(_limit);

  /// The first row of this query, or `null`.
  T? first() => _rows(_limit == null || _limit > 1 ? 1 : _limit).firstOrNull;

  /// How many rows this query reads.
  int count() {
    final statement = SqlStatement()..write('SELECT count(*) FROM (');
    _write(statement: statement, limit: _limit, isWritingColumns: false);
    statement.write(')');
    return _select(statement).single.single! as int;
  }

  /// Whether this query reads at least one row.
  bool exists() {
    final statement = SqlStatement()..write('SELECT EXISTS (');
    _write(statement: statement, limit: _limit == null || _limit > 1 ? 1 : _limit, isWritingColumns: false);
    statement.write(')');
    return _select(statement).single.single == 1;
  }

  /// The rows now, then again after each write of the tables the view
  /// reads, as `Query.stream` does.
  Stream<List<T>> stream({bool isDistinct = true}) =>
      followedRows(owner: _owner, tables: _shape.tables, read: get, isDistinct: isDistinct);

  List<T> _rows(int? limit) {
    final statement = SqlStatement();
    _write(statement: statement, limit: limit, isWritingColumns: true);
    return _select(statement).map((row) => _shape.read(RowValues(row), 0, Loaded.none)).toList();
  }

  List<List<Object?>> _select(SqlStatement statement) =>
      _owner.statements.select(sql: statement.text, parameters: statement.parameters).rows;

  void _write({required SqlStatement statement, required int? limit, required bool isWritingColumns}) {
    statement.write('SELECT ');
    if (isWritingColumns) {
      for (var index = 0; index < _shape.columns.length; index++) {
        statement
          ..write(index == 0 ? '' : ', ')
          ..writeIdentifier(_alias)
          ..write('.')
          ..writeIdentifier(_shape.columns[index]);
      }
    } else {
      statement.write('1');
    }
    statement
      ..write(' FROM ')
      ..writeIdentifier(_shape.name)
      ..write(' AS ')
      ..writeIdentifier(_alias);
    if (_condition case final condition?) {
      statement.write(' WHERE ');
      condition.writeTo(statement);
    }
    for (var index = 0; index < _order.length; index++) {
      final term = _order[index];
      statement
        ..write(index == 0 ? ' ORDER BY ' : ', ')
        ..writeColumn(term.column)
        ..write(term.isDescending ? ' DESC' : ' ASC');
    }
    if (limit != null || _offset != null) {
      statement
        ..write(' LIMIT ')
        ..writeParameter(limit ?? -1);
    }
    if (_offset case final offset?) {
      statement
        ..write(' OFFSET ')
        ..writeParameter(offset);
    }
  }
}
