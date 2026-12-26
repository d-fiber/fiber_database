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

import 'package:fiber_database/src/devtools/query_log.dart';
import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/table/change/followed_rows.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/read/placed_tree.dart';
import 'package:fiber_database/src/table/read/row_loader.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/read/table_reads.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:fiber_database/src/table/write/link_writer.dart';
import 'package:fiber_database/src/table/write/result/field_name.dart';
import 'package:fiber_database/src/table/write/result/rule_broken_exception.dart';
import 'package:fiber_database/src/table/write/result/stale_write_exception.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/result/write_result.dart';
import 'package:fiber_database/src/table/write/rows/row_writes.dart';
import 'package:fiber_database/src/table/write/statement/write_plan.dart';
import 'package:fiber_database/src/table/write/statement/write_statements.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// One table of a [ModuleDatabase], which the table and its queries run
/// through.
@internal
final class TableSession<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    implements TableReads<T> {
  /// How often a table whose rows expire deletes them, on its next write.
  static const Duration purgePeriod = Duration(days: 1);

  /// How many expired rows are deleted at a time, so that a purge never
  /// blocks the other writes long.
  static const int purgeBatch = 500;

  /// The alias of the table in the queries of one table.
  static const String alias = 't0';
  @override
  final ModuleDatabase owner;

  /// What the builder knows of the table.
  final TableShape<T, K, W, U, D> shape;
  @override
  final TableTree tree;

  /// The values its writes send.
  final WritePlan<T, K, W, U, D> plan;

  /// The text of its writes.
  late final WriteStatements<T, K, W, U, D> writes = WriteStatements(plan);

  /// Its writes by draft, by row and by key, which the table, its queries
  /// and its key selections share.
  late final RowWrites<T, K, W, U, D> rows = RowWrites(this);

  /// The writer of its lists.
  late final LinkWriter links = LinkWriter(statements: owner.statements, lists: shape.lists);
  DateTime? _lastPurge;
  late final List<String> _written = [shape.name, for (final list in shape.lists) list.table];
  late final List<String> _deleted = [..._written, ...shape.cascades];
  static const int _restrictCode = 1811;

  /// The text of [selectRows], written once since a wide table names tens
  /// of columns.
  late final String selectRowsText = _selectRowsText();

  /// The text of a read of the row of one key, written once.
  late final String keyLookupText = _keyLookupText();

  /// The table of [shape] in [owner].
  TableSession({required this.owner, required this.shape})
    : tree = TableTree.of(shape: shape, alias: alias),
      plan = WritePlan(shape);

  @override
  String get tableName => shape.name;

  @override
  Condition? visibility([RowScope scope = RowScope.live]) =>
      visibilityOf(shape: shape, alias: alias, scope: scope, now: owner.now());

  /// Deletes the rows that expired, and returns how many.
  ///
  /// An expired row that another row still relates to stays until the
  /// next purge.
  int purgeExpired() {
    final expiry = shape.expiry;
    if (expiry == null) return 0;
    final now = owner.now();
    _lastPurge = now;
    final cutoff = expiry.cutoff(now);
    final table = shape.name;
    var deleted = 0;
    while (true) {
      final identity = shape.rowColumns.map(sqlIdentifier.quote).join(', ');
      final statement = SqlStatement()
        ..write('DELETE FROM ')
        ..writeIdentifier(table)
        ..write(' WHERE ($identity) IN (SELECT $identity FROM ')
        ..writeIdentifier(table)
        ..write(' WHERE ');
      Comparison(
        column: ColumnRef(alias: table, name: expiry.column),
        comparator: ComparisonOperator.lessOrEqual,
        value: cutoff,
      ).writeTo(statement);
      statement
        ..write(' LIMIT ')
        ..writeParameter(purgeBatch)
        ..write(')');
      final int count;
      try {
        count = run(statement);
      } on SqliteException {
        break;
      }
      deleted += count;
      if (count < purgeBatch) break;
    }
    if (deleted > 0) {
      TableChanges.of(database).touched(_deleted);
    }
    return deleted;
  }

  /// Purges the expired rows when the last purge is older than
  /// [purgePeriod], before a write.
  void maintain() {
    if (shape.expiry == null) return;
    final last = _lastPurge;
    if (last == null || owner.now().difference(last) >= purgePeriod) {
      purgeExpired();
    }
  }

  @override
  CommonDatabase get database => owner.database;

  @override
  StatementCache get statements => owner.statements;

  @override
  List<T> read({
    required SqlStatement statement,
    Set<ListShape<Object>> skipped = const {},
    void Function(List<List<Object?>> rows)? raw,
  }) {
    final loader = RowLoader(statements: owner.statements, skipped: skipped);
    final rows = queryLog.timed(sql: statement.text, run: () => loader.select(statement));
    raw?.call(rows);
    final loaded = loader.load(
      rows: rows,
      trees: [PlacedTree(tree: tree, base: 0)],
    );
    return rows.map((row) => shape.read(RowValues(row), 0, loaded)).toList();
  }

  /// The single value of the single row [statement] selects.
  Object? readValue(SqlStatement statement) => _selected(statement).single.single;

  @override
  List<List<Object?>> readRows(SqlStatement statement) => _selected(statement);

  /// The rows [statement] selects; a sum past the largest `int` throws a
  /// [DatabaseSumOverflowError] rather than the error of SQLite.
  List<List<Object?>> _selected(SqlStatement statement) => queryLog.timed(
    sql: statement.text,
    run: () {
      try {
        return owner.statements.select(sql: statement.text, parameters: statement.parameters).rows;
      } on SqliteException catch (failure) {
        if (failure.message != 'integer overflow') rethrow;
        throw DatabaseSumOverflowError(shape.name);
      }
    },
  );

  /// The statement [sql], kept while the lease is held.
  CommonPreparedStatement kept(String sql) => owner.statements.kept(sql);

  /// Runs [statement], and returns how many rows it changed.
  int run(SqlStatement statement) {
    final sql = statement.text;
    return _execute(statement: owner.statements.recent(sql), sql: sql, parameters: statement.parameters);
  }

  /// Runs the statement [sql] with [parameters], and returns how many rows
  /// it changed.
  int runKept({required String sql, required List<Object?> parameters}) =>
      _execute(statement: kept(sql), sql: sql, parameters: parameters);

  int _execute({required CommonPreparedStatement statement, required String sql, required List<Object?> parameters}) =>
      queryLog.timed(
        sql: sql,
        run: () {
          statement.execute(parameters);
          return database.updatedRows;
        },
      );

  /// Runs [execute], or [select] when [checked] is not empty, which
  /// returns the columns [checked] of the rows it changed, and returns how
  /// many rows it changed.
  ///
  /// When [checked] is not empty, [select] runs in a transaction and the
  /// values it returned are checked against the rules of their fields: an
  /// addition can only be checked once added to the value stored. A value
  /// that breaks a rule undoes the write and throws a
  /// [RuleBrokenException].
  int checkedWrite({
    required List<String> checked,
    required int Function() execute,
    required List<List<Object?>> Function() select,
  }) {
    if (checked.isEmpty) return execute();
    return owner.transaction(() {
      final rows = select();
      if (plan.checkRows(rows: rows, columns: checked) case final violation?) {
        throw RuleBrokenException(violation);
      }
      return rows.length;
    });
  }

  /// The rows the statement [sql], kept while the lease is held, returns
  /// with [parameters].
  List<List<Object?>> selectKept({required String sql, required List<Object?> parameters}) =>
      queryLog.timed(sql: sql, run: () => kept(sql).select(parameters).rows);

  /// What [write] returns, or the rule of the table it broke.
  ///
  /// When [changed] says a row changed, the streams of the queries of the
  /// table read again.
  ///
  /// [isDeleting] says the write deleted rows for good, so the tables an
  /// `onDelete` changes along read again too.
  WriteResult<R> capture<R>({
    required R Function() write,
    required bool Function(R value) changed,
    bool isDeleting = false,
  }) {
    final R value;
    try {
      value = write();
    } on StaleWriteException {
      return Rejected(table: shape.name, conflict: WriteConflict.stale);
    } on RuleBrokenException catch (error) {
      return Rejected(table: shape.name, conflict: WriteConflict.invalid, violation: error.violation);
    } on SqliteException catch (error) {
      final conflict = _conflictOf(error);
      if (conflict == null) {
        rethrow;
      }
      return Rejected(table: shape.name, conflict: conflict, fields: fieldsOf(error));
    }
    if (changed(value)) {
      TableChanges.of(database).touched(isDeleting ? _deleted : _written);
    }
    return Written(value);
  }

  /// The fields of the columns [error] names, such as `email` for
  /// `UNIQUE constraint failed: users.email`, or for an index on an
  /// expression the columns of that index.
  List<FieldName> fieldsOf(SqliteException error) {
    final message = error.message;
    const marker = 'constraint failed: ';
    final start = message.indexOf(marker);
    if (start < 0) return const [];
    final named = message.substring(start + marker.length).trim();
    final columns = <String>[];
    if (named.startsWith('index ')) {
      final index = named.substring(6).replaceAll("'", '').trim();
      try {
        for (final row in database.select('SELECT name FROM pragma_index_info(?) ORDER BY seqno', [index])) {
          if (row['name'] case final String column) columns.add(column);
        }
      } on SqliteException {
        return const [];
      }
    } else {
      for (final part in named.split(',')) {
        final dot = part.lastIndexOf('.');
        if (part.substring(0, dot < 0 ? 0 : dot).trim() != shape.name) continue;
        columns.add(part.substring(dot + 1).trim());
      }
    }
    return [
      for (final column in columns)
        if (column != NodeShape.deletedColumn) FieldName(shape.fieldOf(column)),
    ];
  }

  @override
  Object encodedKeyOf(T row) => shape.encodeKey(shape.keyOf(row)).single;

  /// Announces the tables of this table as changed.
  void touched() => TableChanges.of(database).touched(_written);

  /// The conflict of [error], or `null` when it broke no rule of a table.
  ///
  /// A delete refused by a restricted relation comes with the code of a
  /// trigger, so its message tells it apart.
  static WriteConflict? _conflictOf(SqliteException error) =>
      error.extendedResultCode == _restrictCode && error.message.contains('FOREIGN KEY')
      ? WriteConflict.foreignKey
      : WriteConflict.ofCode(error.extendedResultCode);

  /// The rows [read] returns, read again after each write of this table or
  /// of the tables of its related rows and lists.
  @override
  Stream<List<R>> follow<R>({required List<R> Function() read, bool isDistinct = true}) =>
      followedRows(owner: owner, tables: tree.tables, read: read, isDistinct: isDistinct);

  /// A new statement that reads every column of [tree].
  SqlStatement selectRows() => SqlStatement()..write(selectRowsText);

  String _selectRowsText() {
    final statement = SqlStatement()..write('SELECT ');
    tree.writeColumns(statement);
    statement.write(' FROM ');
    tree.writeFrom(statement);
    return statement.text;
  }

  String _keyLookupText() {
    final statement = selectRows()..write(' WHERE ');
    final key = KeyMembership(
      columns: shape.keyColumnNames.map((column) => ColumnRef(alias: alias, name: column)).toList(),
      keys: [List<Object>.filled(shape.keyColumnNames.length, 0)],
    );
    (bothOf(condition: key, also: visibility()) ?? key).writeTo(statement);
    statement.write(' LIMIT 1');
    return statement.text;
  }
}
