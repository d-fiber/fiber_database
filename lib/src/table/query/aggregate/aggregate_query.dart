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

import 'package:fiber_database/src/table/field/field.dart';
import 'package:fiber_database/src/table/query/aggregate/aggregate_value.dart';
import 'package:fiber_database/src/table/query/aggregate/group.dart';
import 'package:fiber_database/src/table/query/aggregate/having_condition.dart';
import 'package:fiber_database/src/table/query/sort_order.dart';
import 'package:fiber_database/src/table/read/row_source.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// Writes the condition of a group on its aggregate.
typedef HavingFilter<V> = HavingCondition Function(AggregateValue<V> value);

/// The groups of a query, each with its key and a total, such as the
/// number of books of each author.
///
/// Use it for a ranking or a summary screen. Narrow it with [having],
/// order and limit it, then run it by [get] or [stream].
///
/// ```dart
/// final prolific = db.books
///     .groupBy((b) => b.author.id)
///     .count()
///     .having((n) => n.gte(3))
///     .orderByValue(SortOrder.descending)
///     .limit(10)
///     .get();
/// ```
@immutable
final class AggregateQuery<K, V> {
  final RowSource _session;
  final String _expression;
  final void Function(SqlStatement statement) _write;
  final Field<Object, K> _key;
  final V Function(Object? value) _decode;
  final Object? Function(V value) _encode;
  final List<HavingCondition> _having;
  final _GroupOrder? _order;
  final int? _limit;

  /// The aggregate [_expression] of the groups of [_key], the rows read
  /// from [_session] by [_write], its values read by [_decode] and written
  /// by [_encode].
  @internal
  const AggregateQuery({
    required this._session,
    required this._expression,
    required this._write,
    required this._key,
    required this._decode,
    required this._encode,
    this._having = const [],
    this._order,
    this._limit,
  });

  AggregateQuery<K, V> _copy({List<HavingCondition>? having, _GroupOrder? order, int? limit}) => AggregateQuery(
    session: _session,
    expression: _expression,
    write: _write,
    key: _key,
    decode: _decode,
    encode: _encode,
    having: having ?? _having,
    order: order ?? _order,
    limit: limit ?? _limit,
  );

  /// The groups whose aggregate meets the condition [filter] writes.
  AggregateQuery<K, V> having(HavingFilter<V> filter) => _copy(having: [..._having, filter(AggregateValue(_encode))]);

  /// The groups in the order of their key.
  AggregateQuery<K, V> orderByKey([SortOrder order = SortOrder.ascending]) => _copy(
    order: _GroupOrder(column: 'k', order: order),
  );

  /// The groups in the order of their aggregate.
  AggregateQuery<K, V> orderByValue([SortOrder order = SortOrder.ascending]) => _copy(
    order: _GroupOrder(column: 'value', order: order),
  );

  /// These groups, [count] at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  AggregateQuery<K, V> limit(int count) => _copy(limit: RangeError.checkNotNegative(count, 'count'));

  /// The groups, each with its key and its aggregate.
  List<Group<K, V>> get() {
    final statement = SqlStatement()..write('SELECT k, $_expression AS value FROM (');
    _write(statement);
    statement.write(') GROUP BY k');
    for (var index = 0; index < _having.length; index++) {
      statement.write(index == 0 ? ' HAVING ' : ' AND ');
      _having[index].writeTo(statement: statement, expression: _expression);
    }
    if (_order case final order?) {
      statement.write(' ORDER BY ${order.column} ${order.order.sql}');
    }
    if (_limit case final limit?) {
      statement
        ..write(' LIMIT ')
        ..writeParameter(limit);
    }
    return _session
        .readRows(statement)
        .map((row) => Group(key: _key.decode(RowValues([row[0]])), value: _decode(row[1])))
        .toList();
  }

  /// The groups now, then again after each write of the table, as
  /// `Query.stream` does.
  Stream<List<Group<K, V>>> stream({bool isDistinct = true}) => _session.follow(read: get, isDistinct: isDistinct);
}

/// The order of the groups: by key or by aggregate.
final class _GroupOrder {
  final String column;
  final SortOrder order;

  const _GroupOrder({required this.column, required this.order});
}
