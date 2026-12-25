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
import 'package:fiber_database/src/schema/comparison/column_fill.dart';
import 'package:fiber_database/src/schema/comparison/schema_difference.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/index_group.dart';
import 'package:fiber_database/src/schema/table/index_schema.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';

/// The differences between the tables of a version, [previous], and the
/// tables the models declare now, [current].
///
/// A difference that only adds (a table, a nullable or defaulted column,
/// an index) comes with the statements that make it. Any other one could
/// lose or misread stored rows, so it is a note that needs a
/// `@MigrationStep`.
///
/// A changed default is recorded too. When the inserts of the table always
/// write the column, the default is never read, so the version only
/// records it, with no statement; when an insert leaves the column out,
/// the table is copied into a new one that has the new default.
final class SchemaComparison {
  /// The name of the module, which starts the name of each of its tables.
  final String module;

  /// The tables of the last version.
  final List<TableSchema> previous;

  /// The tables of the models now.
  final List<TableSchema> current;

  /// By table, then by column, the value the rows already stored take in a
  /// required column added without a default, such as a `@CreatedAt`.
  final Map<String, Map<String, ColumnFill>> fills;

  /// By table, the columns its inserts leave out, whose default the
  /// database writes.
  final Map<String, Set<String>> unwritten;

  /// Whether a table removed from the models is dropped with its rows,
  /// rather than refused.
  final bool isDroppingRemovedTables;
  static const String _becomesUnique =
      'becomes unique, which fails on the rows already stored that hold the '
      'same value twice';

  /// The comparison of [previous] with [current], the tables of the module
  /// [module].
  const SchemaComparison({
    required this.module,
    required this.previous,
    required this.current,
    this.fills = const {},
    this.unwritten = const {},
    this.isDroppingRemovedTables = false,
  });

  /// Every difference, the added tables first, in the order of [current].
  List<SchemaDifference> get differences {
    final before = {for (final table in previous) table.name: table};
    final now = {for (final table in current) table.name: table};
    return [
      for (final table in current)
        if (before[table.name] case final old?)
          ..._tableDifferences(old: old, table: table)
        else
          SchemaDifference(what: 'the table ${table.name} is new', statements: table.createStatements),
      for (final table in previous)
        if (!now.containsKey(table.name))
          if (isDroppingRemovedTables)
            SchemaDifference(
              what:
                  'the table ${table.name} is dropped with its rows '
                  '(allow_drop_tables)',
              statements: [...table.searchDropStatements, 'DROP TABLE IF EXISTS ${sqlIdentifier.quote(table.name)}'],
            )
          else
            SchemaDifference.note(
              'the table ${table.name} was removed or renamed (a renamed '
              "model keeps its table with @Table(name: '${_suffixHint(table)}'), "
              'and a table dropped with its rows is the builder option '
              'allow_drop_tables: true)',
            ),
    ];
  }

  String _suffixHint(TableSchema table) {
    final prefix = '${module}_';
    return table.name.startsWith(prefix) ? table.name.substring(prefix.length) : table.name;
  }

  List<SchemaDifference> _tableDifferences({required TableSchema old, required TableSchema table}) {
    final fills = this.fills[table.name] ?? const {};
    final unwritten = this.unwritten[table.name] ?? const {};
    final copies = <String>[];
    final copied = <String, String>{};
    final differences = <SchemaDifference>[];
    for (final column in table.columns) {
      final before = old.column(column.name);
      if (before == null) {
        final fill = fills[column.name];
        if (fill != null && _fillable(column)) {
          copied[column.name] = fill.sql;
          copies.add(
            'the column ${column.name} of ${table.name} is new and required, '
            'kept by the table: the rows already stored take ${fill.what}',
          );
        } else {
          differences.add(_added(table: table, column: column));
        }
        continue;
      }
      differences.addAll(_columnDifferences(table: table, before: before, column: column));
      if (before.defaultSql == column.defaultSql) continue;
      final what =
          'the default of the column ${column.name} of ${table.name} changes '
          'from ${before.defaultSql ?? 'none'} to ${column.defaultSql ?? 'none'}';
      if (unwritten.contains(column.name)) {
        copies.add('$what, which the inserts of the table rely on');
      } else {
        differences.add(
          SchemaDifference(
            what:
                '$what, which the inserts never read since they always '
                'write the column: only the history records it',
            statements: const [],
          ),
        );
      }
    }
    differences.addAll([
      for (final column in old.columns)
        if (table.column(column.name) == null)
          SchemaDifference.note(
            'the column ${column.name} of ${table.name} was removed or renamed '
            '(a renamed field keeps its column with '
            "@ColumnName('${column.name}'), or renames it with "
            "@RenamedFrom('${column.name}'))",
          ),
      ..._groupDifferences(old: old, table: table),
      ..._liveDifferences(old: old, table: table),
      ..._searchDifferences(old: old, table: table),
      if (old.isWithoutRowId != table.isWithoutRowId)
        SchemaDifference.note(
          'the table ${table.name} ${table.isWithoutRowId ? 'becomes' : 'stops being'} '
          'WITHOUT ROWID, which SQLite only does by copying every row into a '
          'new table',
        ),
    ]);
    if (copies.isEmpty) return differences;
    if (differences.any((difference) => !difference.isAutomatic)) {
      return [
        ...differences,
        for (final copy in copies)
          SchemaDifference.note(
            '$copy; SQLite cannot make this change with ALTER TABLE, so the '
            'step copies the table: CREATE TABLE a new one shaped as the '
            'model, INSERT INTO it the rows with SELECT, giving '
            '${_copiedHint(copied)}, DROP TABLE the old one, ALTER TABLE '
            'RENAME the new one to ${table.name}, then CREATE its indexes '
            'again',
          ),
      ];
    }
    return [
      SchemaDifference(
        what: '${copies.join('; ')}: the table is copied into a new one',
        statements: table.rebuildStatements(from: old, fills: copied),
      ),
    ];
  }

  static String _copiedHint(Map<String, String> copied) => copied.isEmpty
      ? 'each column its value'
      : [for (final MapEntry(:key, :value) in copied.entries) '$value AS $key'].join(', ');

  /// Whether the rows already stored can take one value in [column]: not
  /// a key, a reference nor a unique column.
  static bool _fillable(ColumnSchema column) =>
      column.isRequired &&
      column.defaultSql == null &&
      !column.isPrimary &&
      !column.isUnique &&
      column.references == null;

  /// The unique indexes of [table] dropped and created again when they
  /// start or stop leaving the trash out, for a table with soft delete.
  static List<SchemaDifference> _liveDifferences({required TableSchema old, required TableSchema table}) {
    if (old.isUniqueAmongLive == table.isUniqueAmongLive) return const [];
    final what = table.isUniqueAmongLive
        ? 'leaves the rows in the trash out, so that a deleted row no longer '
              'blocks a new one'
        : 'holds the rows in the trash again';
    SchemaDifference recreated({required IndexSchema before, required IndexSchema now}) => SchemaDifference(
      what:
          'the unique index of ${now.columns.join(', ')} of ${table.name} '
          '$what',
      statements: [before.dropSql, now.createSql],
    );
    return [
      for (final column in table.columns)
        if (column.isUnique && (old.column(column.name)?.isUnique ?? false))
          recreated(before: old.indexesOf(old.column(column.name)!).first, now: table.indexesOf(column).first),
      for (final group in table.indexGroups)
        if (group.isUnique && old.indexGroups.contains(group))
          recreated(before: old.indexOf(group), now: table.indexOf(group)),
    ];
  }

  static List<SchemaDifference> _groupDifferences({required TableSchema old, required TableSchema table}) => [
    for (final group in table.indexGroups)
      if (!old.indexGroups.contains(group)) _addedGroup(table: table, group: group),
    for (final group in old.indexGroups)
      if (!table.indexGroups.contains(group))
        SchemaDifference(
          what:
              'the columns ${group.columns.join(', ')} of ${table.name} lose '
              'their ${group.isUnique ? 'unique ' : ''}index',
          statements: [old.indexOf(group).dropSql],
        ),
  ];

  static SchemaDifference _addedGroup({required TableSchema table, required IndexGroup group}) {
    final columns = group.columns.join(', ');
    if (group.isUnique) {
      return SchemaDifference.note(
        'the columns $columns of ${table.name} become unique together, which '
        'fails on the rows already stored that hold the same values twice',
      );
    }
    return SchemaDifference(
      what: 'the columns $columns of ${table.name} get an index',
      statements: [table.indexOf(group).createSql],
    );
  }

  static List<SchemaDifference> _searchDifferences({required TableSchema old, required TableSchema table}) {
    if (const ListEquality<String>().equals(old.searchColumns, table.searchColumns)) {
      return const [];
    }
    return [
      SchemaDifference(
        what: table.searchColumns.isEmpty
            ? 'the search of ${table.name} is removed'
            : 'the search of ${table.name} reads '
                  '${table.searchColumns.join(', ')}',
        statements: [...old.searchDropStatements, ...table.searchCreateStatements(isRebuilding: true)],
      ),
    ];
  }

  static SchemaDifference _added({required TableSchema table, required ColumnSchema column}) {
    final where = 'the column ${column.name} of ${table.name}';
    final isDefaultSet = column.defaultSql != null;
    final problem = column.isPrimary
        ? 'is a new primary key, which changes the key of every row'
        : column.defaultSql?.startsWith('(') ?? false
        ? 'is new with a default computed at each insert, @Default.now(), '
              'which SQLite cannot add to a table that has rows (make it '
              'nullable without the default, or write a step)'
        : column.isRequired && column.defaultSql == null
        ? 'is new and required with no default, so the rows already stored '
              'would have no value for it (make it nullable, or give its '
              'constructor parameter a constant default)'
        : column.isRequired && column.references != null
        ? 'is new, required and refers to another table, which SQLite cannot '
              'add to a table that has rows (make it nullable)'
        : column.isRequired && column.isUnique
        ? 'is new, required and unique, so every row already stored would '
              'take the same default (make it nullable)'
        : column.isUnique && isDefaultSet
        ? 'is new, unique and has a default, so every row already stored '
              'would take that same value (remove the default)'
        : column.references != null && isDefaultSet
        ? 'is new, refers to another table and has a default, which SQLite '
              'cannot add to a table (remove the default)'
        : null;
    if (problem != null) return SchemaDifference.note('$where $problem');
    final alter =
        'ALTER TABLE ${sqlIdentifier.quote(table.name)} ADD COLUMN '
        '${column.definition}';
    return SchemaDifference(
      what: '$where is new',
      statements: [alter, for (final index in table.indexesOf(column)) index.createSql],
    );
  }

  static List<SchemaDifference> _columnDifferences({
    required TableSchema table,
    required ColumnSchema before,
    required ColumnSchema column,
  }) {
    final where = 'the column ${column.name} of ${table.name}';
    final notes = [
      if (before.kind != column.kind) 'changes from ${before.description} to ${column.description}',
      if (before.isRequired && !column.isRequired) 'becomes nullable',
      if (!before.isRequired && column.isRequired) 'becomes required',
      if (!before.isPrimary && column.isPrimary) 'becomes the primary key',
      if (before.isPrimary && !column.isPrimary) 'stops being the primary key',
      if (before.isPrimary && column.isPrimary && before.isAutoIncrement != column.isAutoIncrement)
        'changes whether SQLite gives its keys',
      if (before.references != column.references) 'changes the row of another table it refers to',
      if (!before.isUnique && column.isUnique) _becomesUnique,
    ];
    return [
      for (final note in notes) SchemaDifference.note('$where $note'),
      ..._indexDifferences(table: table, before: before, column: column),
    ];
  }

  static List<SchemaDifference> _indexDifferences({
    required TableSchema table,
    required ColumnSchema before,
    required ColumnSchema column,
  }) {
    final where = 'the column ${column.name} of ${table.name}';
    final wanted = [
      if (column.isUnique && before.isUnique) IndexSchema(table: table.name, columns: [column.name], isUnique: true),
      if (column.isIndexed) IndexSchema(table: table.name, columns: [column.name], isUnique: false),
    ];
    final had = [
      if (before.isUnique) IndexSchema(table: table.name, columns: [column.name], isUnique: true),
      if (before.isIndexed) IndexSchema(table: table.name, columns: [column.name], isUnique: false),
    ];
    return [
      for (final index in wanted)
        if (!had.contains(index)) SchemaDifference(what: '$where gets an index', statements: [index.createSql]),
      for (final index in had)
        if (!wanted.contains(index) && !(index.isUnique && column.isUnique))
          SchemaDifference(
            what: '$where loses its ${index.isUnique ? 'unique ' : ''}index',
            statements: [index.dropSql],
          ),
    ];
  }
}
