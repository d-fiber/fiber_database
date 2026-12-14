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
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/index_group.dart';
import 'package:fiber_database/src/schema/table/index_schema.dart';
import 'package:meta/meta.dart';

/// One table, as its model declares it: its name, its columns, its indexes
/// and the columns its full-text search reads.
///
/// The table refuses a value of the wrong type.
@immutable
final class TableSchema {
  /// The name of the table, starting with the name of its module.
  final String name;

  /// The columns, in the order of the fields of the model.
  final List<ColumnSchema> columns;

  /// The indexes on several columns, in the order of their declaration.
  final List<IndexGroup> indexGroups;

  /// The text columns of its full-text search, empty for a table without
  /// one.
  final List<String> searchColumns;

  /// Whether the rows are stored by their primary key only.
  final bool isWithoutRowId;

  /// Whether the unique indexes only hold the rows out of the trash, for a
  /// table with soft delete: a deleted row never blocks a new one holding
  /// the same values.
  final bool isUniqueAmongLive;

  /// The hidden column of the deleted rows of a table with soft delete.
  static const String deletedColumn = 'deleted_at';

  /// The table [name] with [columns], in the order of the fields.
  const TableSchema({
    required this.name,
    required this.columns,
    this.indexGroups = const [],
    this.searchColumns = const [],
    this.isWithoutRowId = false,
    this.isUniqueAmongLive = false,
  });

  /// The column named [name], or `null`.
  ColumnSchema? column(String name) => columns.firstWhereOrNull((column) => column.name == name);

  /// The columns of the primary key, in order.
  List<ColumnSchema> get keyColumns => [
    for (final column in columns)
      if (column.isPrimary) column,
  ];

  /// Whether the primary key holds several columns.
  bool get isKeyComposite => keyColumns.length > 1;

  /// The indexes of the columns marked unique or indexed, a unique one
  /// first when a column is both, then the indexes of the groups.
  List<IndexSchema> get indexes => [
    for (final column in columns) ...indexesOf(column),
    for (final group in indexGroups) indexOf(group),
  ];

  /// The indexes of [column] in this table.
  List<IndexSchema> indexesOf(ColumnSchema column) => [
    if (column.isUnique) IndexSchema(table: name, columns: [column.name], isUnique: true, isLive: isUniqueAmongLive),
    if (column.isIndexed) IndexSchema(table: name, columns: [column.name], isUnique: false),
  ];

  /// The index of [group] in this table.
  IndexSchema indexOf(IndexGroup group) => IndexSchema(
    table: name,
    columns: group.columns,
    isUnique: group.isUnique,
    isLive: group.isUnique && isUniqueAmongLive,
  );

  /// The name of the table of its full-text search.
  String get searchTable => '${name}_search';

  /// The statement that creates this table.
  String get createSql {
    final isComposite = isKeyComposite;
    final parts = [
      for (final column in columns)
        if (isComposite) column.definitionWithoutKey else column.definition,
      if (isComposite) 'PRIMARY KEY (${keyColumns.map((column) => SqlIdentifier.quote(column.name)).join(', ')})',
    ];
    return 'CREATE TABLE ${SqlIdentifier.quote(name)} (${parts.join(', ')}) '
        'STRICT${isWithoutRowId ? ', WITHOUT ROWID' : ''}';
  }

  /// The statements that create this table, its indexes and its search.
  List<String> get createStatements => [
    createSql,
    for (final index in indexes) index.createSql,
    ...searchCreateStatements(isRebuilding: false),
  ];

  /// The statements that create the full-text search of this table and the
  /// triggers that keep it in step with the rows, empty for a table without
  /// one; with [isRebuilding], the rows already stored are indexed too.
  List<String> searchCreateStatements({required bool isRebuilding}) {
    if (searchColumns.isEmpty) return const [];
    final search = SqlIdentifier.quote(searchTable);
    final table = SqlIdentifier.quote(name);
    final quoted = searchColumns.map(SqlIdentifier.quote).join(', ');
    String values(String row) => searchColumns.map((column) => '$row.${SqlIdentifier.quote(column)}').join(', ');
    final insert = 'INSERT INTO $search (rowid, $quoted) VALUES (new.rowid, ${values('new')});';
    final delete =
        "INSERT INTO $search ($search, rowid, $quoted) VALUES ('delete', "
        'old.rowid, ${values('old')});';
    final create =
        'CREATE VIRTUAL TABLE $search USING fts5($quoted, content=$table, '
        "content_rowid='rowid', tokenize='unicode61 remove_diacritics 2')";
    String trigger({required String event, required String body}) =>
        'CREATE TRIGGER ${SqlIdentifier.quote('${searchTable}_$event')} AFTER '
        '${event.toUpperCase()} ON $table BEGIN $body END';
    return [
      create,
      trigger(event: 'insert', body: insert),
      trigger(event: 'delete', body: delete),
      trigger(event: 'update', body: '$delete $insert'),
      if (isRebuilding) "INSERT INTO $search ($search) VALUES ('rebuild')",
    ];
  }

  /// The statements that drop the full-text search of this table and its
  /// triggers, empty for a table without one.
  List<String> get searchDropStatements => searchColumns.isEmpty
      ? const []
      : [
          for (final event in const ['insert', 'delete', 'update'])
            'DROP TRIGGER IF EXISTS ${SqlIdentifier.quote('${searchTable}_$event')}',
          'DROP TABLE IF EXISTS ${SqlIdentifier.quote(searchTable)}',
        ];

  /// The statements that copy the rows of [from], the version before of
  /// this table, into a new table shaped as this one, which then takes its
  /// name: what SQLite needs to change a column in a way `ALTER TABLE`
  /// cannot, such as its default.
  ///
  /// Each column takes the value of the column of the same name in [from],
  /// or else its value in [fills], its default or null. The indexes and
  /// the search are created again, and the counter of a key the database
  /// gives is kept, so that a key is never given twice. The steps run with
  /// the foreign keys off, so the rows of the other tables that refer to
  /// this one keep pointing to the same keys.
  List<String> rebuildStatements({required TableSchema from, Map<String, String> fills = const {}}) {
    final copy = '_rebuild_$name';
    final quotedCopy = SqlIdentifier.quote(copy);
    final quoted = SqlIdentifier.quote(name);
    final shape = TableSchema(name: copy, columns: columns, isWithoutRowId: isWithoutRowId);
    final values = [
      for (final column in columns)
        if (from.column(column.name) != null)
          SqlIdentifier.quote(column.name)
        else
          fills[column.name] ?? column.defaultSql ?? 'NULL',
    ];
    final names = columns.map((column) => SqlIdentifier.quote(column.name)).join(', ');
    final insert =
        'INSERT INTO $quotedCopy ($names) SELECT ${values.join(', ')} '
        'FROM $quoted';
    final sequence = [
      "DELETE FROM sqlite_sequence WHERE name = '$copy'",
      "INSERT INTO sqlite_sequence (name, seq) SELECT '$copy', seq FROM sqlite_sequence WHERE name = '$name'",
    ];
    return [
      ...from.searchDropStatements,
      shape.createSql,
      insert,
      if (columns.any((column) => column.isAutoIncrement)) ...sequence,
      'DROP TABLE $quoted',
      'ALTER TABLE $quotedCopy RENAME TO $quoted',
      for (final index in indexes) index.createSql,
      ...searchCreateStatements(isRebuilding: true),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is TableSchema &&
      other.name == name &&
      const ListEquality<ColumnSchema>().equals(other.columns, columns) &&
      const ListEquality<IndexGroup>().equals(other.indexGroups, indexGroups) &&
      const ListEquality<String>().equals(other.searchColumns, searchColumns) &&
      other.isWithoutRowId == isWithoutRowId &&
      other.isUniqueAmongLive == isUniqueAmongLive;

  @override
  int get hashCode => Object.hash(
    name,
    Object.hashAll(columns),
    Object.hashAll(indexGroups),
    Object.hashAll(searchColumns),
    isWithoutRowId,
    isUniqueAmongLive,
  );
}
