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

import 'dart:typed_data';

import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/table/change/transaction.dart';
import 'package:fiber_database/src/table/shape/column_rule.dart';
import 'package:fiber_database/src/table/transfer/table_export.dart';
import 'package:fiber_database/src/table/transfer/transfer_problem.dart';
import 'package:fiber_database/src/table/transfer/transfer_result.dart';
import 'package:fiber_database/src/table/write/result/field_name.dart';
import 'package:fiber_database/src/table/write/result/violation.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// Every row of the table [table] of [database], every column included.
@internal
TableExport exportTable({required CommonDatabase database, required String table}) {
  final result = database.select('SELECT * FROM ${sqlIdentifier.quote(table)}');
  return TableExport(
    table: table,
    columns: result.columnNames,
    rows: [for (final row in result.rows) List<Object?>.of(row)],
  );
}

/// Writes the rows of [tables] in [database], all or none: the tables of
/// [replace] lose their rows first, the rows of the others are merged by
/// their key. Each value is checked against the [rules] of its table, by
/// table, as an insert checks it, and the rows written are read back by
/// [readBack] before they are kept: a value the tables cannot read, such
/// as the name of a value an enum does not have, refuses the import.
/// Returns how many rows it wrote, or why it wrote none.
@internal
TransferResult importTables({
  required CommonDatabase database,
  required List<TableExport> tables,
  required Set<String> replace,
  Map<String, List<ColumnRule>> rules = const {},
  void Function()? readBack,
}) {
  for (final table in tables) {
    final columns = _columnsOf(database: database, table: table.table);
    if (columns.isEmpty) {
      return TransferRejected(problem: TransferProblem.table, detail: 'the table ${table.table} does not exist');
    }
    for (final column in table.columns) {
      if (!columns.contains(column) || !sqlIdentifier.isValid(column)) {
        return TransferRejected(
          problem: TransferProblem.column,
          detail: 'the table ${table.table} has no column $column',
        );
      }
    }
    for (final row in table.rows) {
      if (row.length != table.columns.length || !row.every(_isValue)) {
        return TransferRejected(
          problem: TransferProblem.constraint,
          detail:
              'a row of ${table.table} is not ${table.columns.length} values '
              '(numbers, texts, bytes or null)',
        );
      }
    }
    if (_brokenRule(table: table, rules: rules[table.table] ?? const []) case final rejected?) {
      return rejected;
    }
  }
  try {
    return runTransaction(
      database: database,
      action: () {
        database.execute('PRAGMA defer_foreign_keys = ON');
        for (final name in replace) {
          database.execute('DELETE FROM ${sqlIdentifier.quote(name)}');
        }
        var count = 0;
        for (final table in tables) {
          count += _insert(database: database, table: table, isMerging: !replace.contains(table.table));
        }
        _readBack(readBack);
        return Transferred(count);
      },
    );
  } on SqliteException catch (error) {
    return TransferRejected(problem: TransferProblem.constraint, detail: error.message);
  } on _UnreadableRows catch (error) {
    return TransferRejected(problem: TransferProblem.constraint, detail: 'a row cannot be read back: ${error.cause}');
  }
}

/// Runs [readBack], and throws an [_UnreadableRows] when it fails, so that
/// the transaction of the import keeps nothing.
void _readBack(void Function()? readBack) {
  if (readBack == null) return;
  try {
    readBack();
  } on Object catch (error) {
    throw _UnreadableRows(error);
  }
}

/// A row written by an import that its table cannot read.
final class _UnreadableRows implements Exception {
  /// Why the row cannot be read.
  final Object cause;

  const _UnreadableRows(this.cause);
}

/// The rejection of the first value of [table] that breaks one of
/// [rules], or `null`.
TransferRejected? _brokenRule({required TableExport table, required List<ColumnRule> rules}) {
  if (rules.isEmpty) return null;
  final checked = <int, ColumnRule>{
    for (final rule in rules)
      if (table.columns.indexOf(rule.column) case final index when index >= 0) index: rule,
  };
  if (checked.isEmpty) return null;
  for (var row = 0; row < table.rows.length; row++) {
    final values = table.rows[row];
    for (final MapEntry(key: index, value: rule) in checked.entries) {
      final value = values[index];
      if (value == null || rule.rule.accepts(value)) continue;
      final violation = Violation(field: FieldName(rule.field), rule: rule.rule);
      return TransferRejected(
        problem: TransferProblem.invalid,
        detail: 'row $row of ${table.table}: $violation',
        table: table.table,
        row: row,
        violation: violation,
      );
    }
  }
  return null;
}

bool _isValue(Object? value) =>
    value == null || value is int || value is double || value is String || value is Uint8List;

Set<String> _columnsOf({required CommonDatabase database, required String table}) {
  if (!sqlIdentifier.isValid(table)) return const {};
  return {
    for (final row in database.select('SELECT name FROM pragma_table_info(?)', [table])) row['name'] as String,
  };
}

int _insert({required CommonDatabase database, required TableExport table, required bool isMerging}) {
  if (table.rows.isEmpty) return 0;
  final columns = table.columns.map(sqlIdentifier.quote).toList();
  final update = [for (final column in columns) '$column = excluded.$column'].join(', ');
  final statement = database.prepare(
    'INSERT INTO ${sqlIdentifier.quote(table.table)} (${columns.join(', ')}) '
    'VALUES (${List.filled(columns.length, '?').join(', ')})'
    '${isMerging ? ' ON CONFLICT DO UPDATE SET $update' : ''}',
  );
  try {
    table.rows.forEach(statement.execute);
  } finally {
    statement.close();
  }
  return table.rows.length;
}
