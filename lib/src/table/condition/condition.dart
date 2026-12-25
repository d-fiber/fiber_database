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

import 'dart:convert';
import 'dart:typed_data';

import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/text_position.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// A condition a row of a table meets, made by the typed columns of a
/// `where`, such as `o.text.eq('Buy milk')`.
///
/// Two conditions combine with `&` and `|`.
@immutable
sealed class Condition {
  const Condition();

  /// The condition that this one and [other] both hold.
  Condition operator &(Condition other) => Conjunction([this, other]);

  /// The condition that this one or [other] holds.
  Condition operator |(Condition other) => Disjunction([this, other]);

  /// Writes this condition to [statement].
  @internal
  void writeTo(SqlStatement statement);

  /// The aliases of the tables this condition reads, the tables of a
  /// subquery left out.
  @internal
  Set<String> get aliases;
}

/// A column compared with a value.
final class Comparison extends Condition {
  /// The column compared.
  final ColumnRef column;

  /// How it is compared.
  final ComparisonOperator comparator;

  /// The value, as stored.
  final Object value;

  /// The condition that [column] compares to [value] by [comparator].
  const Comparison({required this.column, required this.comparator, required this.value});

  @override
  Set<String> get aliases => {column.alias};

  @override
  void writeTo(SqlStatement statement) => statement
    ..writeColumn(column)
    ..write(' ${comparator.sql} ')
    ..writeParameter(value);
}

/// A column compared with another column of the query, such as the key a
/// join links two tables by.
final class ColumnComparison extends Condition {
  /// The column on the left.
  final ColumnRef column;

  /// How the two columns are compared.
  final ComparisonOperator comparator;

  /// The column on the right.
  final ColumnRef other;

  /// The condition that [column] compares to [other] by [comparator].
  const ColumnComparison({required this.column, required this.comparator, required this.other});

  @override
  Set<String> get aliases => {column.alias, other.alias};

  @override
  void writeTo(SqlStatement statement) => statement
    ..writeColumn(column)
    ..write(' ${comparator.sql} ')
    ..writeColumn(other);
}

/// A column whose value is one of the values another query selects, such
/// as a book among the books one of whose tags has a label.
final class InSubquery extends Condition {
  /// The column of the outer query.
  final ColumnRef column;

  /// Writes the column the subquery selects and its `FROM` part, its
  /// joins included.
  final void Function(SqlStatement statement) select;

  /// The condition of the rows of the subquery.
  final Condition condition;

  /// The condition that [column] is one of the values [select] selects
  /// from the rows that meet [condition].
  const InSubquery({required this.column, required this.select, required this.condition});

  @override
  Set<String> get aliases => {column.alias};

  @override
  void writeTo(SqlStatement statement) {
    statement
      ..writeColumn(column)
      ..write(' IN (SELECT ');
    select(statement);
    statement.write(' WHERE ');
    condition.writeTo(statement);
    statement.write(')');
  }
}

/// A column that holds null, or does not.
final class NullCheck extends Condition {
  /// The column checked.
  final ColumnRef column;

  /// Whether the column must be null.
  final bool isNull;

  /// The condition that [column] is null, or is not when [isNull] is
  /// `false`.
  const NullCheck({required this.column, required this.isNull});

  @override
  Set<String> get aliases => {column.alias};

  @override
  void writeTo(SqlStatement statement) => statement
    ..writeColumn(column)
    ..write(isNull ? ' IS NULL' : ' IS NOT NULL');
}

/// A column that holds one of several values, any number of them.
final class Membership extends Condition {
  /// The most values written one by one; a longer list is written as one
  /// array, so that it never reaches the limit on the number of values of
  /// a statement.
  static const int boundAtMost = 100;

  /// The column checked.
  final ColumnRef column;

  /// The values, as stored.
  final List<Object> values;

  /// The condition that [column] holds one of [values], none of them null.
  const Membership({required this.column, required this.values});

  @override
  Set<String> get aliases => {column.alias};

  @override
  void writeTo(SqlStatement statement) {
    statement
      ..writeColumn(column)
      ..write(' IN (');
    if (values.length > boundAtMost && _writeArray(statement)) {
      statement.write(')');
      return;
    }
    for (var index = 0; index < values.length; index++) {
      if (index > 0) {
        statement.write(', ');
      }
      statement.writeParameter(values[index]);
    }
    statement.write(')');
  }

  /// Writes [values] as one array, and returns whether it could.
  ///
  /// JSON has no infinity nor NaN, so an infinite double is written as
  /// `9e999`, which SQLite reads back as the infinity of its sign, and a
  /// NaN as `null`, which, as the NaN bound alone, matches no row.
  bool _writeArray(SqlStatement statement) {
    if (values.every((value) => value is Uint8List)) {
      statement
        ..write('SELECT unhex(value) FROM json_each(')
        ..writeParameter(jsonEncode([for (final value in values) _hex(value as Uint8List)]))
        ..write(')');
      return true;
    }
    final isJson = values.every((value) => value is int || value is String || value is double);
    if (!isJson) return false;
    statement
      ..write('SELECT value FROM json_each(')
      ..writeParameter(
        values.any((value) => value is double && !value.isFinite)
            ? '[${values.map(_json).join(',')}]'
            : jsonEncode([
                for (final value in values)
                  if (value case final String text) _wellFormed(text) else value,
              ]),
      )
      ..write(')');
    return true;
  }

  /// [text] with each lone surrogate replaced by U+FFFD, as a bound text
  /// reaches SQLite: JSON would write it as an escape that SQLite reads
  /// back as other bytes, and the text would match no row.
  static String _wellFormed(String text) {
    if (!text.codeUnits.any(_isSurrogate)) return text;
    return String.fromCharCodes([
      for (final rune in text.runes)
        if (_isSurrogate(rune)) 0xfffd else rune,
    ]);
  }

  static bool _isSurrogate(int code) => code >= 0xd800 && code <= 0xdfff;

  static String _json(Object value) => switch (value) {
    double(isNaN: true) => 'null',
    double(isInfinite: true) => value > 0 ? '9e999' : '-9e999',
    final String text => jsonEncode(_wellFormed(text)),
    _ => jsonEncode(value),
  };

  static String _hex(Uint8List bytes) {
    final text = StringBuffer();
    for (final byte in bytes) {
      text.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return '$text';
  }
}

/// The key of a row among several keys, of one column or more.
final class KeyMembership extends Condition {
  /// The columns of the key, in order.
  final List<ColumnRef> columns;

  /// The keys, each one a value per column, as stored.
  final List<List<Object>> keys;

  /// The condition that the key of [columns] is one of [keys].
  const KeyMembership({required this.columns, required this.keys});

  @override
  Set<String> get aliases => {for (final column in columns) column.alias};

  @override
  void writeTo(SqlStatement statement) {
    if (columns.length == 1) {
      Membership(column: columns.single, values: [for (final key in keys) key.single]).writeTo(statement);
      return;
    }
    statement.write('(');
    for (var index = 0; index < columns.length; index++) {
      statement
        ..write(index == 0 ? '' : ', ')
        ..writeColumn(columns[index]);
    }
    statement.write(') IN (VALUES ');
    for (var row = 0; row < keys.length; row++) {
      statement.write(row == 0 ? '(' : ', (');
      for (var index = 0; index < keys[row].length; index++) {
        statement
          ..write(index == 0 ? '' : ', ')
          ..writeParameter(keys[row][index]);
      }
      statement.write(')');
    }
    statement.write(')');
  }
}

/// A column whose value lies between two values, both included.
final class Range extends Condition {
  /// The column checked.
  final ColumnRef column;

  /// The smallest value accepted, as stored.
  final Object low;

  /// The greatest value accepted, as stored.
  final Object high;

  /// The condition that [column] lies between [low] and [high].
  const Range({required this.column, required this.low, required this.high});

  @override
  Set<String> get aliases => {column.alias};

  @override
  void writeTo(SqlStatement statement) => statement
    ..writeColumn(column)
    ..write(' BETWEEN ')
    ..writeParameter(low)
    ..write(' AND ')
    ..writeParameter(high);
}

/// A text column that holds a text at a [position].
///
/// Each match but [TextPosition.anywhereIgnoringCase] and
/// [TextPosition.pattern] tells upper case from lower case, as `==` does
/// in Dart.
final class TextMatch extends Condition {
  /// The column checked.
  final ColumnRef column;

  /// The text looked for.
  final String text;

  /// Where the text is looked for.
  final TextPosition position;

  /// The condition that [column] holds [text], never empty, at
  /// [position].
  const TextMatch({required this.column, required this.text, required this.position});

  @override
  Set<String> get aliases => {column.alias};

  /// The SQL matches compare the bytes of the texts in UTF-8, or use
  /// `instr`, since `substr` on a text and `LIKE` stop at its first NUL
  /// character: a text that holds one would match wrongly.
  @override
  void writeTo(SqlStatement statement) {
    switch (position) {
      case TextPosition.start:
        final bytes = utf8.encode(text);
        statement
          ..write('substr(CAST(')
          ..writeColumn(column)
          ..write(' AS BLOB), 1, ')
          ..writeParameter(bytes.length)
          ..write(') = ')
          ..writeParameter(bytes);
      case TextPosition.end:
        final bytes = utf8.encode(text);
        statement
          ..write('substr(CAST(')
          ..writeColumn(column)
          ..write(' AS BLOB), ')
          ..writeParameter(-bytes.length)
          ..write(') = ')
          ..writeParameter(bytes);
      case TextPosition.anywhere:
        statement
          ..write('instr(')
          ..writeColumn(column)
          ..write(', ')
          ..writeParameter(text)
          ..write(') > 0');
      case TextPosition.anywhereIgnoringCase:
        statement
          ..write('instr(lower(')
          ..writeColumn(column)
          ..write('), lower(')
          ..writeParameter(text)
          ..write(')) > 0');
      case TextPosition.pattern:
        statement
          ..write('(instr(')
          ..writeColumn(column)
          ..write(', char(0)) = 0 AND ')
          ..writeColumn(column)
          ..write(' LIKE ')
          ..writeParameter(text)
          ..write(')');
    }
  }
}

/// The condition that every one of [conditions] holds.
final class Conjunction extends Condition {
  /// The conditions, at least one.
  final List<Condition> conditions;

  /// The condition that each of [conditions] holds.
  const Conjunction(this.conditions);

  @override
  Set<String> get aliases => {for (final condition in conditions) ...condition.aliases};

  @override
  void writeTo(SqlStatement statement) => _writeGroup(statement: statement, conditions: conditions, separator: ' AND ');
}

/// The condition that at least one of [conditions] holds.
final class Disjunction extends Condition {
  /// The conditions, at least one.
  final List<Condition> conditions;

  /// The condition that one of [conditions] holds.
  const Disjunction(this.conditions);

  @override
  Set<String> get aliases => {for (final condition in conditions) ...condition.aliases};

  @override
  void writeTo(SqlStatement statement) => _writeGroup(statement: statement, conditions: conditions, separator: ' OR ');
}

/// The condition that [condition] does not hold: a row where it is false
/// or unknown, because a column is null, is kept.
final class Negation extends Condition {
  /// The condition negated.
  final Condition condition;

  /// The condition that [condition] does not hold.
  const Negation(this.condition);

  @override
  Set<String> get aliases => condition.aliases;

  @override
  void writeTo(SqlStatement statement) {
    statement.write('(');
    condition.writeTo(statement);
    statement.write(') IS NOT TRUE');
  }
}

/// The condition no row meets, such as a membership in no value.
final class MatchesNothing extends Condition {
  /// The condition no row meets.
  const MatchesNothing();

  @override
  Set<String> get aliases => const {};

  @override
  void writeTo(SqlStatement statement) => statement.write('0');
}

/// A condition built again each time it is written, such as the rows not
/// yet expired, whose cutoff moves with the clock: a query kept and run
/// later, or read again by a stream, compares with the time of that run.
final class Deferred extends Condition {
  /// Builds the condition, the same text each time.
  final Condition Function() build;

  @override
  final Set<String> aliases;

  /// The condition [build] gives when it is written, which reads the
  /// tables of [aliases].
  const Deferred({required this.build, required this.aliases});

  @override
  void writeTo(SqlStatement statement) => build().writeTo(statement);
}

void _writeGroup({required SqlStatement statement, required List<Condition> conditions, required String separator}) {
  statement.write('(');
  for (var index = 0; index < conditions.length; index++) {
    if (index > 0) {
      statement.write(separator);
    }
    conditions[index].writeTo(statement);
  }
  statement.write(')');
}
