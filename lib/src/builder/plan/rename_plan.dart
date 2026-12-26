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

import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/foreign_key.dart';
import 'package:fiber_database/src/schema/table/index_group.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:meta/meta.dart';
import 'package:source_gen/source_gen.dart';

/// The renames of tables and columns that `@Table(renamedFrom: ...)` and
/// `@RenamedFrom` ask for, applied to the tables of the last version: the
/// tables as they are once renamed, and the statements that rename them.
///
/// A rename whose old name is in no table of the last version, because a
/// build already recorded it, does nothing, so the annotation may stay.
/// The indexes and the search of a renamed table or column are dropped
/// under their old names and created again under the new ones, since their
/// names follow the names of their table and columns.
@immutable
final class RenamePlan {
  /// The tables of the last version, renamed.
  final List<TableSchema> tables;

  /// The statements that rename them, empty when nothing is renamed.
  final List<String> statements;

  const RenamePlan._({required this.tables, required this.statements});

  /// The renames of [package] applied to [previous].
  ///
  /// Throws an [InvalidGenerationSourceError] when a rename is ambiguous:
  /// its old and its new name both in the last version.
  factory RenamePlan.of({required PackageSpec package, required List<TableSchema> previous}) {
    final module = package.module;
    var tables = [...previous];
    final renames = <String>[];
    final touched = <String>{};
    TableSchema? find(String name) => tables.where((table) => table.name == name).firstOrNull;

    void renameTable({required String from, required String to, required String what}) {
      if (find(from) == null) return;
      if (find(to) != null) {
        throw InvalidGenerationSourceError(
          '$what is renamed from $from, but the last version holds both '
          '$from and $to: remove the rename, or write a @MigrationStep that '
          'merges them.',
        );
      }
      renames.add(
        'ALTER TABLE ${sqlIdentifier.quote(from)} RENAME TO '
        '${sqlIdentifier.quote(to)}',
      );
      touched
        ..remove(from)
        ..add(to);
      tables = tables
          .map(
            (table) => _withReferences(
              table: table.name == from ? _renamed(table: table, name: to) : table,
              from: from,
              to: to,
              column: null,
            ),
          )
          .toList();
    }

    for (final model in package.models) {
      final current = model.tableIn(module);
      if (model.renamedFrom case final old?) {
        final from = '${module}_$old';
        renameTable(from: from, to: current, what: 'The table of ${model.className}');
        for (final list in model.lists) {
          renameTable(
            from: '${from}_${snakeCase(list.name)}',
            to: model.listTableIn(module: module, field: list),
            what: 'The list ${model.className}.${list.name}',
          );
        }
      }
      for (final field in model.fields) {
        final column = switch (field) {
          ValueField(:final column) || KeyHolderField(:final column) => column,
          ListField() || EmbeddedField() => null,
        };
        final old = field.renamedFrom;
        if (column == null || old == null || old == column) continue;
        final table = find(current);
        if (table == null || table.column(old) == null) continue;
        if (table.column(column) != null) {
          throw InvalidGenerationSourceError(
            'The field "${field.name}" of ${model.className} is renamed from '
            '$old, but the last version of $current holds both $old and '
            '$column: remove the @RenamedFrom, or write a @MigrationStep '
            'that merges them.',
          );
        }
        renames.add(
          'ALTER TABLE ${sqlIdentifier.quote(current)} RENAME COLUMN '
          '${sqlIdentifier.quote(old)} TO ${sqlIdentifier.quote(column)}',
        );
        touched.add(current);
        tables = tables
            .map(
              (each) => _withReferences(
                table: each.name == current ? _renamedColumn(table: each, from: old, to: column) : each,
                from: current,
                to: current,
                column: _ColumnRename(from: old, to: column),
              ),
            )
            .toList();
      }
    }
    if (renames.isEmpty) return RenamePlan._(tables: previous, statements: const []);
    final after = {for (final table in tables) table.name: table};
    final originals = [
      for (final table in previous)
        if (!after.containsKey(table.name) || touched.contains(table.name)) table,
    ];
    final dropped = [
      for (final table in originals) ...[
        ...table.searchDropStatements,
        for (final index in table.indexes) index.dropSql,
      ],
    ];
    final created = [
      for (final name in touched)
        if (after[name] case final table?) ...[
          for (final index in table.indexes) index.createSql,
          ...table.searchCreateStatements(true),
        ],
    ];
    return RenamePlan._(tables: tables, statements: [...dropped, ...renames, ...created]);
  }

  static TableSchema _renamed({required TableSchema table, required String name}) => TableSchema(
    name: name,
    columns: table.columns,
    indexGroups: table.indexGroups,
    searchColumns: table.searchColumns,
    isWithoutRowId: table.isWithoutRowId,
  );

  static TableSchema _renamedColumn({required TableSchema table, required String from, required String to}) {
    String rename(String column) => column == from ? to : column;
    return TableSchema(
      name: table.name,
      columns: [
        for (final column in table.columns)
          if (column.name == from) _columnNamed(column: column, name: to) else column,
      ],
      indexGroups: table.indexGroups
          .map((group) => IndexGroup(columns: group.columns.map(rename).toList(), isUnique: group.isUnique))
          .toList(),
      searchColumns: table.searchColumns.map(rename).toList(),
      isWithoutRowId: table.isWithoutRowId,
    );
  }

  static ColumnSchema _columnNamed({required ColumnSchema column, required String name}) => ColumnSchema(
    name: name,
    kind: column.kind,
    isRequired: column.isRequired,
    isPrimary: column.isPrimary,
    isAutoIncrement: column.isAutoIncrement,
    isUnique: column.isUnique,
    isIndexed: column.isIndexed,
    defaultSql: column.defaultSql,
    references: column.references,
  );

  /// [table] whose references to the table [from] point to [to], and to
  /// the renamed column of [column] when given, as SQLite rewrites them.
  static TableSchema _withReferences({
    required TableSchema table,
    required String from,
    required String to,
    required _ColumnRename? column,
  }) => TableSchema(
    name: table.name,
    columns: table.columns
        .map(
          (each) => switch (each.references) {
            final reference? when reference.table == from => ColumnSchema(
              name: each.name,
              kind: each.kind,
              isRequired: each.isRequired,
              isPrimary: each.isPrimary,
              isAutoIncrement: each.isAutoIncrement,
              isUnique: each.isUnique,
              isIndexed: each.isIndexed,
              defaultSql: each.defaultSql,
              references: ForeignKey(
                table: to,
                column: column != null && reference.column == column.from ? column.to : reference.column,
                onDelete: reference.onDelete,
              ),
            ),
            _ => each,
          },
        )
        .toList(),
    indexGroups: table.indexGroups,
    searchColumns: table.searchColumns,
    isWithoutRowId: table.isWithoutRowId,
  );
}

/// A column renamed from [from] to [to].
final class _ColumnRename {
  final String from;
  final String to;

  const _ColumnRename({required this.from, required this.to});
}
