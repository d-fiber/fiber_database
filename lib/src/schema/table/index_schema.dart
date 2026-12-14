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

import 'package:collection/collection.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:meta/meta.dart';

/// An index on one or several columns of a table, unique or not.
///
/// Its name comes from the table and the columns, so two versions name the
/// same index the same way.
@immutable
final class IndexSchema {
  /// The table of the index.
  final String table;

  /// The columns the index sorts, in order.
  final List<String> columns;

  /// Whether two rows never hold the same values in [columns].
  final bool isUnique;

  /// Whether the index only holds the rows out of the trash of a table with
  /// soft delete, so that a deleted row never blocks a new one holding the
  /// same values.
  final bool isLive;

  /// The index of the columns [columns] of [table], of the rows out of the
  /// trash only when [isLive].
  const IndexSchema({required this.table, required this.columns, required this.isUnique, this.isLive = false});

  /// The name of the index.
  String get name => '${table}_${columns.join('_')}_${isUnique ? 'unique' : 'index'}';

  /// The statement that creates this index.
  String get createSql =>
      'CREATE ${isUnique ? 'UNIQUE ' : ''}INDEX ${SqlIdentifier.quote(name)} '
      'ON ${SqlIdentifier.quote(table)} '
      '(${columns.map(SqlIdentifier.quote).join(', ')})'
      '${isLive ? ' WHERE ${SqlIdentifier.quote(TableSchema.deletedColumn)} IS NULL' : ''}';

  /// The statement that drops this index.
  String get dropSql => 'DROP INDEX IF EXISTS ${SqlIdentifier.quote(name)}';

  @override
  bool operator ==(Object other) =>
      other is IndexSchema &&
      other.table == table &&
      const ListEquality<String>().equals(other.columns, columns) &&
      other.isUnique == isUnique &&
      other.isLive == isLive;

  @override
  int get hashCode => Object.hash(table, Object.hashAll(columns), isUnique, isLive);
}
