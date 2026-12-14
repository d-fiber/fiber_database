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
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/write/statement/insert_statement.dart';
import 'package:fiber_database/src/table/write/statement/update_columns.dart';
import 'package:fiber_database/src/table/write/statement/update_texts.dart';
import 'package:fiber_database/src/table/write/statement/write_plan.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// The text of the writes of a table, written once and run again with new
/// values.
@internal
final class WriteStatements<
  T extends Object,
  K extends Object,
  W extends Where<W>,
  U extends Updates<U>,
  D extends Object
> {
  /// The values the writes send.
  final WritePlan<T, K, W, U, D> plan;

  /// `INSERT` of the [WritePlan.insertColumns], returning every column
  /// unless the plan knows the row.
  late final String insert = insertStatementOf(
    table: _shape.name,
    columns: plan.insertColumns,
    returning: plan.isRowKnownOnInsert ? const [] : _shape.columns,
  ).text;

  /// The upsert of every column of a model by its key, returning every
  /// column unless the plan knows the row, written only over the row that
  /// holds the version of the model.
  late final String upsert = _upsert(
    columns: _shape.columns,
    conflict: _shape.keyColumnNames,
    isVersionGuarded: true,
    isReturning: !plan.isRowKnownOnUpsert,
  );

  /// The groups of columns an upsert may name as its conflict: the unique
  /// groups of the table, then its key when no group is the key.
  late final List<List<String>> conflictGroups = [
    ..._shape.uniqueGroups,
    if (!_shape.uniqueGroups.any(_isKey)) _shape.keyColumnNames,
  ];
  late final List<String?> _upsertsBy = List.filled(conflictGroups.length, null);
  late final List<UpdateTexts<U>?> _upsertsUpdating = List.filled(conflictGroups.length * 2, null);

  /// The updates of the row of a key, one text per set of columns: the
  /// values [UpdateColumns.assigned], the `@UpdatedAt`, the amounts
  /// [UpdateColumns.added], then the key, and the cutoff of the expiry of
  /// the table.
  late final UpdateTexts<U> updateByKey = UpdateTexts(_updateByKey);

  /// The indexes, among the columns of the table, of the values an update
  /// of a model sets: every column but the key, unless the key is every
  /// column, the `@CreatedAt` and the `@Version` it increments.
  late final List<int> _updatedIndexes = [
    for (var index = 0; index < _shape.columns.length; index++)
      if (_isUpdated(_shape.columns[index])) index,
  ];

  /// `UPDATE` of every column of a model over the row with its key, and
  /// its version when it has one, which it increments; a row deleted by a
  /// soft delete or expired is left alone.
  late final String update = _update();

  /// `DELETE` of the row with a key.
  late final String delete = _delete();

  /// The writes of the table of [plan].
  WriteStatements(this.plan);

  TableShape<T, K, W, U, D> get _shape => plan.shape;

  bool _isKey(List<String> group) =>
      group.length == _shape.keyColumnNames.length && group.every(_shape.keyColumnNames.contains);

  /// The upsert of a draft by the columns of the conflict group at [group],
  /// returning every column, since the row it replaces keeps its key.
  String upsertBy(int group) => _upsertsBy[group] ??= _upsert(
    columns: plan.insertColumns,
    conflict: conflictGroups[group],
    isVersionGuarded: false,
    isReturning: true,
  );

  /// The upserts of a draft by the columns of the conflict group at
  /// [group] that, on a conflict, write only the columns of a typed update
  /// over the row stored, returning every column when [isReturning].
  UpdateTexts<U> upsertUpdating({required int group, required bool isReturning}) =>
      _upsertsUpdating[group * 2 + (isReturning ? 1 : 0)] ??= UpdateTexts(
        (columns) => _upsertUpdating(conflict: conflictGroups[group], columns: columns, isReturning: isReturning),
      );

  String _upsertUpdating({required List<String> conflict, required UpdateColumns columns, required bool isReturning}) {
    final statement = insertStatementOf(table: _shape.name, columns: plan.insertColumns, returning: const [])
      ..write(' ON CONFLICT (')
      ..writeIdentifiers(conflict)
      ..write(')');
    _writeConflictScope(statement);
    statement.write(' DO UPDATE SET ');
    final expired = _expiredCondition();
    _writeSet(
      statement: statement,
      columns: columns,
      writeTime: (column) {
        statement
          ..write('excluded.')
          ..writeIdentifier(column);
      },
      expired: expired,
    );
    if (expired != null) {
      for (final column in plan.insertColumns) {
        if (_shape.keyColumnNames.contains(column) ||
            conflict.contains(column) ||
            columns.assigned.contains(column) ||
            columns.added.contains(column) ||
            column == _shape.updatedAt ||
            column == _shape.version) {
          continue;
        }
        _writeRevived(statement: statement, column: column, expired: expired);
      }
    }
    _writeRestore(statement);
    if (isReturning) {
      statement
        ..write(' RETURNING ')
        ..writeIdentifiers(_shape.columns);
    } else {
      _writeReturningRuled(statement: statement, columns: columns);
    }
    return statement.text;
  }

  /// Writes ` RETURNING` of the columns of [columns] added to whose field
  /// has a rule, so that the write checks the sums it stored.
  void _writeReturningRuled({required SqlStatement statement, required UpdateColumns columns}) {
    final ruled = plan.ruledColumnsOf(columns.added);
    if (ruled.isEmpty) return;
    statement
      ..write(' RETURNING ')
      ..writeIdentifiers(ruled);
  }

  /// On a table whose rows expire, the condition of an upsert that tells
  /// that the row it writes over has expired, measured from the time of
  /// the insert, or `null`.
  String? _expiredCondition() {
    final expiry = _shape.expiry;
    if (expiry == null) return null;
    final column = SqlIdentifier.quote(expiry.column);
    return '$column <= excluded.$column - ${expiry.lifetime.inMicroseconds}';
  }

  /// Writes the assignment of [column] that takes the value of the insert
  /// over a row that has [expired], and keeps the value stored otherwise:
  /// an upsert over an expired row writes it as new.
  void _writeRevived({required SqlStatement statement, required String column, required String expired}) {
    statement
      ..write(', ')
      ..writeIdentifier(column)
      ..write(' = CASE WHEN $expired THEN excluded.')
      ..writeIdentifier(column)
      ..write(' ELSE ')
      ..writeIdentifier(column)
      ..write(' END');
  }

  /// Writes, on a table with soft delete, the scope of the conflict target
  /// of an upsert: its unique values hold among the rows out of the trash,
  /// and the key of a row in the trash still conflicts, which brings it
  /// back.
  void _writeConflictScope(SqlStatement statement) {
    if (!_shape.isSoftDelete) return;
    statement
      ..write(' WHERE ')
      ..writeIdentifier(NodeShape.deletedColumn)
      ..write(' IS NULL');
  }

  /// Writes, on a table with soft delete, the assignment that brings back
  /// a row an upsert writes over: a row written again is no longer
  /// deleted.
  void _writeRestore(SqlStatement statement) {
    if (!_shape.isSoftDelete) return;
    statement
      ..write(', ')
      ..writeIdentifier(NodeShape.deletedColumn)
      ..write(' = NULL');
  }

  String _updateByKey(UpdateColumns columns) {
    final statement = SqlStatement()
      ..write('UPDATE ')
      ..writeIdentifier(_shape.name)
      ..write(' SET ');
    _writeSet(statement: statement, columns: columns, writeTime: (_) => statement.write('?'));
    statement.write(' WHERE ');
    _writeKey(statement);
    if (_shape.isSoftDelete) {
      statement
        ..write(' AND ')
        ..writeIdentifier(NodeShape.deletedColumn)
        ..write(' IS NULL');
    }
    if (_shape.expiry case final expiry?) {
      statement
        ..write(' AND ')
        ..writeIdentifier(expiry.column)
        ..write(' > ?');
    }
    _writeReturningRuled(statement: statement, columns: columns);
    return statement.text;
  }

  /// Writes the assignments of [columns]: each value set, the
  /// `@UpdatedAt` written by [writeTime], each amount added, and the
  /// `@Version` incremented.
  void _writeSet({
    required SqlStatement statement,
    required UpdateColumns columns,
    required void Function(String column) writeTime,
    String? expired,
  }) {
    var isFirst = true;
    void start(String column) {
      statement
        ..write(isFirst ? '' : ', ')
        ..writeIdentifier(column)
        ..write(' = ');
      isFirst = false;
    }

    for (final column in columns.assigned) {
      start(column);
      statement.write('?');
    }
    if (_shape.updatedAt case final column?) {
      start(column);
      writeTime(column);
    }
    for (final column in [...columns.added, ?_shape.version]) {
      start(column);
      if (expired != null && column != _shape.version) {
        statement
          ..write('CASE WHEN $expired THEN excluded.')
          ..writeIdentifier(column)
          ..write(' ELSE ')
          ..writeIdentifier(column)
          ..write(' + ? END');
        continue;
      }
      statement
        ..writeIdentifier(column)
        ..write(column == _shape.version ? ' + 1' : ' + ?');
    }
  }

  bool _isUpdated(String column) =>
      !(_shape.keyColumnNames.contains(column) && _shape.columns.length > _shape.keyColumnNames.length) &&
      column != _shape.createdAt &&
      column != _shape.version;

  String _update() {
    final version = _shape.version;
    final statement = SqlStatement()
      ..write('UPDATE ')
      ..writeIdentifier(_shape.name)
      ..write(' SET ');
    var isFirst = true;
    for (final column in _shape.columns) {
      if (column != version && !_isUpdated(column)) continue;
      statement
        ..write(isFirst ? '' : ', ')
        ..writeIdentifier(column)
        ..write(' = ');
      if (column == version) {
        statement
          ..writeIdentifier(column)
          ..write(' + 1');
      } else {
        statement.write('?');
      }
      isFirst = false;
    }
    statement.write(' WHERE ');
    _writeKey(statement);
    if (version != null) {
      statement
        ..write(' AND ')
        ..writeIdentifier(version)
        ..write(' = ?');
    }
    if (_shape.isSoftDelete) {
      statement
        ..write(' AND ')
        ..writeIdentifier(NodeShape.deletedColumn)
        ..write(' IS NULL');
    }
    if (_shape.expiry case final expiry?) {
      statement
        ..write(' AND ')
        ..writeIdentifier(expiry.column)
        ..write(' > ?');
    }
    return statement.text;
  }

  String _delete() {
    final statement = SqlStatement()
      ..write('DELETE FROM ')
      ..writeIdentifier(_shape.name)
      ..write(' WHERE ');
    _writeKey(statement);
    return statement.text;
  }

  void _writeKey(SqlStatement statement) {
    final keyColumns = _shape.keyColumnNames;
    for (var index = 0; index < keyColumns.length; index++) {
      statement
        ..write(index == 0 ? '' : ' AND ')
        ..writeIdentifier(keyColumns[index])
        ..write(' = ?');
    }
  }

  /// The values [update] takes for a model whose columns hold [values]
  /// and whose key is [key].
  List<Object?> updateParameters({required List<Object?> values, required List<Object> key, required DateTime now}) => [
    for (final index in _updatedIndexes) values[index],
    ...key,
    if (_shape.version case final version?) values[plan.indexOf(version)],
    if (_shape.expiry case final expiry?) expiry.cutoff(now),
  ];

  /// `INSERT ... ON CONFLICT (conflict) DO UPDATE`, which writes [columns]
  /// and on a conflict replaces every column but the key, the conflict
  /// columns and the `@CreatedAt`, its `@Version` incremented, only when
  /// it matches the version written for [isVersionGuarded].
  String _upsert({
    required List<String> columns,
    required List<String> conflict,
    required bool isVersionGuarded,
    required bool isReturning,
  }) {
    final keyColumns = _shape.keyColumnNames;
    final version = _shape.version;
    final updated = [
      for (final column in columns)
        if (!keyColumns.contains(column) && !conflict.contains(column) && column != _shape.createdAt) column,
    ];
    final statement = SqlStatement()
      ..write('INSERT INTO ')
      ..writeIdentifier(_shape.name)
      ..write(' (')
      ..writeIdentifiers(columns)
      ..write(') VALUES (')
      ..write(List.filled(columns.length, '?').join(', '))
      ..write(') ON CONFLICT (')
      ..writeIdentifiers(conflict)
      ..write(')');
    _writeConflictScope(statement);
    statement.write(' DO UPDATE SET ');
    final set = updated.isEmpty ? [conflict.first] : updated;
    for (var index = 0; index < set.length; index++) {
      final column = set[index];
      statement
        ..write(index == 0 ? '' : ', ')
        ..writeIdentifier(column)
        ..write(' = ');
      if (column == version) {
        statement
          ..writeIdentifier(column)
          ..write(' + 1');
      } else {
        statement
          ..write('excluded.')
          ..writeIdentifier(column);
      }
    }
    final createdAt = _shape.createdAt;
    final expired = _expiredCondition();
    if (!isVersionGuarded && createdAt != null && expired != null) {
      _writeRevived(statement: statement, column: createdAt, expired: expired);
    }
    _writeRestore(statement);
    if (version != null && isVersionGuarded) {
      statement
        ..write(' WHERE ')
        ..writeIdentifier(version)
        ..write(' = excluded.')
        ..writeIdentifier(version);
    }
    if (isReturning) {
      statement
        ..write(' RETURNING ')
        ..writeIdentifiers(_shape.columns);
    }
    return statement.text;
  }
}
