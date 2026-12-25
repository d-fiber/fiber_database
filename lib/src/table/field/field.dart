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

import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/condition/text_position.dart';
import 'package:fiber_database/src/table/field/add_condition.dart';
import 'package:fiber_database/src/table/field/sql_encoder.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:meta/meta.dart';

/// A typed column of a table, as a `where` or an `order` receives it.
///
/// Each field offers the conditions that make sense for its type: [Field]
/// compares for equality, [OrderedField] adds `gt`, `lt` and `between`, and
/// [StringField] adds the text matches. The nullable variants add `isNull`
/// and `isNotNull`.
///
/// ```dart
/// db.notes.where((o) => o.text.startsWith('Buy').priority.eq(Priority.high));
/// ```
sealed class TableField<W extends Object> {
  final AddCondition<W> _add;

  /// The column, in the table of the query it belongs to.
  final ColumnRef column;

  TableField({required this._add, required this.column});
}

/// A column compared for equality: `eq`, `neq` and `isIn`.
///
/// [V] is the Dart type of the column, nullable for a column that takes
/// null, where `eq(null)` finds the rows that hold null.
base class Field<W extends Object, V> extends TableField<W> {
  final SqlEncoder<V> _encode;
  final SqlDecoder<V> _decode;

  /// The column [column], added to its `Where` by [add], whose values
  /// [_encode] writes and [_decode] reads.
  @internal
  Field({required super.add, required super.column, required this._encode, required this._decode});

  /// The value of the first column of [row], read as this column reads it,
  /// for a projection or an aggregate.
  @internal
  V decode(RowValues row) => _decode(row);

  /// [value] as stored.
  @internal
  Object? encode(V value) => _encode(value);

  /// The rows whose value is [value]; for null, the rows that hold null.
  W eq(V value) => _add(switch (_stored(value)) {
    final Object sql => Comparison(column: column, comparator: ComparisonOperator.equal, value: sql),
    null => NullCheck(column: column, isNull: true),
  });

  /// The rows whose value is not [value]; for null, the rows that hold a
  /// value. A row that holds null is kept when [value] is not null, as `!=`
  /// does in Dart.
  W neq(V value) => _add(switch (_stored(value)) {
    final Object sql => Comparison(column: column, comparator: ComparisonOperator.notEqual, value: sql),
    null => NullCheck(column: column, isNull: false),
  });

  /// The rows whose value is one of [values]; an empty list matches
  /// nothing, and a null in it matches the rows that hold null.
  W isIn(Iterable<V> values) {
    final encoded = [for (final value in values) _stored(value)];
    final present = encoded.whereType<Object>().toList(growable: false);
    final membership = present.isEmpty ? const MatchesNothing() : Membership(column: column, values: present);
    return _add(
      encoded.contains(null) ? Disjunction([membership, NullCheck(column: column, isNull: true)]) : membership,
    );
  }

  /// The rows whose value equals the value of [other], a column of the same
  /// type, nullable or not, of another table of the query, such as the key a
  /// join links to.
  ///
  /// A row where either column holds null is not kept.
  ///
  /// ```dart
  /// db.books.join(
  ///   other: db.people,
  ///   on: (first, second) =>
  ///       first.editorId.eqColumn(second.id),
  /// );
  /// ```
  W eqColumn(Field<Object, V?> other) =>
      _add(ColumnComparison(column: column, comparator: ComparisonOperator.equal, other: other.column));

  /// [value] compared by [comparator]; a null matches nothing, since null
  /// has no order.
  W _compare({required ComparisonOperator comparator, required V value}) => _add(switch (_stored(value)) {
    final Object sql => Comparison(column: column, comparator: comparator, value: sql),
    null => const MatchesNothing(),
  });

  /// [value] as a condition compares it: a NaN is null, as it is stored,
  /// so that `eq(double.nan)` finds the rows written with a NaN.
  Object? _stored(V value) => switch (_encode(value)) {
    double(isNaN: true) => null,
    final sql => sql,
  };
}

/// The null checks of a column that takes null.
base mixin _NullChecks<W extends Object> on TableField<W> {
  /// The rows whose value is null.
  W isNull() => _add(NullCheck(column: column, isNull: true));

  /// The rows whose value is not null.
  W isNotNull() => _add(NullCheck(column: column, isNull: false));
}

/// A column compared for equality that takes null.
final class NullableField<W extends Object, V extends Object> extends Field<W, V?> with _NullChecks<W> {
  /// The column [column], added to its `Where` by [add], whose values
  /// [encode] writes and [decode] reads.
  @internal
  NullableField({required super.add, required super.column, required super.encode, required super.decode});
}

/// A column whose values have an order: a number, a date, a duration or a
/// text.
base class OrderedField<W extends Object, V> extends Field<W, V> {
  /// The column [column], added to its `Where` by [add], whose values
  /// [encode] writes and [decode] reads.
  @internal
  OrderedField({required super.add, required super.column, required super.encode, required super.decode});

  /// The rows whose value is greater than [value].
  W gt(V value) => _compare(comparator: ComparisonOperator.greater, value: value);

  /// The rows whose value is greater than or equal to [value].
  W gte(V value) => _compare(comparator: ComparisonOperator.greaterOrEqual, value: value);

  /// The rows whose value is less than [value].
  W lt(V value) => _compare(comparator: ComparisonOperator.less, value: value);

  /// The rows whose value is less than or equal to [value].
  W lte(V value) => _compare(comparator: ComparisonOperator.lessOrEqual, value: value);

  /// The rows whose value lies between [low] and [high], both included; a
  /// null bound matches nothing.
  W between({required V low, required V high}) {
    final from = _stored(low);
    final to = _stored(high);
    return _add(from == null || to == null ? const MatchesNothing() : Range(column: column, low: from, high: to));
  }
}

/// A column with an order that takes null.
base class NullableOrderedField<W extends Object, V extends Object> extends OrderedField<W, V?> with _NullChecks<W> {
  /// The column [column], added to its `Where` by [add], whose values
  /// [encode] writes and [decode] reads.
  @internal
  NullableOrderedField({required super.add, required super.column, required super.encode, required super.decode});
}

/// The text matches of a text column, which tell upper case from lower
/// case unless they say otherwise.
base mixin _TextConditions<W extends Object> on TableField<W> {
  /// The rows whose text starts with [prefix].
  W startsWith(String prefix) => _match(text: prefix, position: TextPosition.start);

  /// The rows whose text ends with [suffix].
  W endsWith(String suffix) => _match(text: suffix, position: TextPosition.end);

  /// The rows whose text holds [text].
  W contains(String text) => _match(text: text, position: TextPosition.anywhere);

  /// The rows whose text holds [text], whatever the case of its letters
  /// from A to Z: `é` and `É` still differ.
  W containsIgnoringCase(String text) => _match(text: text, position: TextPosition.anywhereIgnoringCase);

  /// The rows whose text matches [pattern], where `%` stands for any text
  /// and `_` for any one character, whatever the case of the letters from
  /// A to Z. A text that holds the NUL character never matches a pattern.
  ///
  /// ```dart
  /// db.notes.where((o) => o.text.like('Buy % today'));
  /// ```
  ///
  /// Throws an [ArgumentError] when [pattern] holds the NUL character,
  /// which a pattern cannot match.
  W like(String pattern) {
    if (pattern.contains('\u0000')) {
      throw ArgumentError.value(pattern, 'pattern', 'A pattern cannot hold the NUL character');
    }
    return _add(TextMatch(column: column, text: pattern, position: TextPosition.pattern));
  }

  W _match({required String text, required TextPosition position}) => _add(
    text.isEmpty ? NullCheck(column: column, isNull: false) : TextMatch(column: column, text: text, position: position),
  );
}

/// A text column: a `String`, or an extension type over one.
final class StringField<W extends Object, V> extends OrderedField<W, V> with _TextConditions<W> {
  /// The column [column], added to its `Where` by [add], whose values
  /// [encode] writes and [decode] reads.
  @internal
  StringField({required super.add, required super.column, required super.encode, required super.decode});
}

/// A text column that takes null.
final class NullableStringField<W extends Object, V extends Object> extends NullableOrderedField<W, V>
    with _TextConditions<W> {
  /// The column [column], added to its `Where` by [add], whose values
  /// [encode] writes and [decode] reads.
  @internal
  NullableStringField({required super.add, required super.column, required super.encode, required super.decode});
}
