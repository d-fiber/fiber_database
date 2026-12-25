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

import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/sql/sql_type.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/foreign_key.dart';
import 'package:meta/meta.dart';

/// One column of a table, as its model declares it, kept in the history of
/// each version.
@immutable
final class ColumnSchema {
  /// The name of the column, a lowercase identifier.
  final String name;

  /// What the Dart value of the column is.
  final ValueKind kind;

  /// Whether the column refuses null.
  final bool isRequired;

  /// Whether the column is the primary key of its table.
  final bool isPrimary;

  /// Whether the database gives the key of each new row, never reusing one.
  final bool isAutoIncrement;

  /// Whether two rows never hold the same value, through a unique index.
  final bool isUnique;

  /// Whether an index makes the searches on this column fast.
  final bool isIndexed;

  /// The value a new column takes in the rows already stored, as SQL, or
  /// `null` when it has none.
  final String? defaultSql;

  /// The row of another table this column refers to, or `null`.
  final ForeignKey? references;

  /// The column [name] holding values of [kind].
  const ColumnSchema({
    required this.name,
    required this.kind,
    required this.isRequired,
    this.isPrimary = false,
    this.isAutoIncrement = false,
    this.isUnique = false,
    this.isIndexed = false,
    this.defaultSql,
    this.references,
  });

  /// The stored type of the column.
  SqlType get sqlType => kind.sqlType;

  /// The definition of this column in a `CREATE TABLE` or an
  /// `ALTER TABLE ... ADD COLUMN`.
  String get definition => _definition(isWithKey: true);

  /// The definition of this column in a table whose primary key holds
  /// several columns, declared by the table rather than by its columns.
  String get definitionWithoutKey => _definition(isWithKey: false);

  String _definition({required bool isWithKey}) {
    final parts = [sqlIdentifier.quote(name), sqlType.sql];
    if (isWithKey && isPrimary && isAutoIncrement) {
      parts.add('PRIMARY KEY AUTOINCREMENT');
    } else {
      if (isRequired) {
        parts.add('NOT NULL');
      }
      if (isWithKey && isPrimary) {
        parts.add('PRIMARY KEY');
      }
    }
    if (defaultSql case final value?) {
      parts.add('DEFAULT $value');
    }
    if (references case final reference?) {
      parts.add(reference.sql);
    }
    return parts.join(' ');
  }

  /// This column in a sentence: its type, and whether it takes null.
  String get description => '${sqlType.sql} (${kind.name}${isRequired ? '' : ', nullable'})';

  @override
  bool operator ==(Object other) =>
      other is ColumnSchema &&
      other.name == name &&
      other.kind == kind &&
      other.isRequired == isRequired &&
      other.isPrimary == isPrimary &&
      other.isAutoIncrement == isAutoIncrement &&
      other.isUnique == isUnique &&
      other.isIndexed == isIndexed &&
      other.defaultSql == defaultSql &&
      other.references == references;

  @override
  int get hashCode =>
      Object.hash(name, kind, isRequired, isPrimary, isAutoIncrement, isUnique, isIndexed, defaultSql, references);
}
