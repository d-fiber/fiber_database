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
import 'package:fiber_database/src/table/query/aggregate/aggregate_query.dart';
import 'package:fiber_database/src/table/read/row_source.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// Writes the query of the rows of a query, whose columns [columns]
/// writes.
typedef RowsWriter = void Function(SqlStatement statement, void Function(SqlStatement statement) columns);

/// The rows of a query in groups of the same value of a column, to count,
/// sum or measure each group: what `groupBy` returns.
///
/// [W] is the typed columns of the table, [K] the value of the groups.
///
/// ```dart
/// final perAuthor = db.books.groupBy((b) => b.author.id).count().get();
/// ```
@immutable
final class GroupedQuery<W extends Object, K> {
  final RowSource _session;
  final W _columns;
  final Field<Object, K> _key;
  final RowsWriter _write;

  /// The groups of the column [_key] of the rows [_write] writes, read from
  /// [_session], whose typed columns are [_columns].
  @internal
  const GroupedQuery({required this._session, required this._columns, required this._key, required this._write});

  /// How many rows each group holds.
  AggregateQuery<K, int> count() =>
      _aggregate(expression: 'count(*)', value: null, decode: (value) => value! as int, encode: (value) => value);

  /// The sum of the numbers of [column] in each group, 0 when they are all
  /// null.
  ///
  /// The sum of an `int` column is exact, past 2^53 too; one past the
  /// largest `int` throws a [DatabaseSumOverflowError] rather than answer a
  /// wrong number.
  AggregateQuery<K, N> sum<N extends num>(OrderedField<Object, N?> Function(W o) column) => _aggregate(
    expression: 'coalesce(sum(v), 0)',
    value: column(_columns),
    decode: (value) => _numberAs<N>(value as num? ?? 0),
    encode: (value) => value,
  );

  /// The mean of the numbers of [column] in each group, or `null` when
  /// they are all null.
  AggregateQuery<K, double?> avg(OrderedField<Object, num?> Function(W o) column) => _aggregate(
    expression: 'avg(v)',
    value: column(_columns),
    decode: (value) => value as double?,
    encode: (value) => value,
  );

  /// The smallest value of [column] in each group, or `null` when they are
  /// all null.
  AggregateQuery<K, V?> min<V extends Object>(OrderedField<Object, V?> Function(W o) column) {
    final field = column(_columns);
    return _aggregate(
      expression: 'min(v)',
      value: field,
      decode: (value) => value == null ? null : field.decode(RowValues([value])),
      encode: field.encode,
    );
  }

  /// The greatest value of [column] in each group, or `null` when they are
  /// all null.
  AggregateQuery<K, V?> max<V extends Object>(OrderedField<Object, V?> Function(W o) column) {
    final field = column(_columns);
    return _aggregate(
      expression: 'max(v)',
      value: field,
      decode: (value) => value == null ? null : field.decode(RowValues([value])),
      encode: field.encode,
    );
  }

  AggregateQuery<K, V> _aggregate<V>({
    required String expression,
    required Field<Object, Object?>? value,
    required V Function(Object? value) decode,
    required Object? Function(V value) encode,
  }) => AggregateQuery(
    session: _session,
    expression: expression,
    write: (statement) => _write(statement, (statement) {
      statement
        ..writeColumn(_key.column)
        ..write(' AS k');
      if (value != null) {
        statement
          ..write(', ')
          ..writeColumn(value.column)
          ..write(' AS v');
      }
    }),
    key: _key,
    decode: decode,
    encode: encode,
  );

  static N _numberAs<N extends num>(num value) {
    if (0 is N && 0.0 is! N) return value.toInt() as N;
    return value is N ? value : value.toDouble() as N;
  }
}
