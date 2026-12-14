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

import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/change/followed_rows.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/read/placed_tree.dart';
import 'package:fiber_database/src/table/read/row_loader.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/read/table_reads.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/relation/included.dart';
import 'package:fiber_database/src/table/relation/reverse_shape.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// The rows of a query, each one with the rows of a reverse relation that
/// relate to it, such as each author with their books: what `including`
/// returns.
///
/// Run it by [get], [first], [one] or [stream].
///
/// ```dart
/// for (final Included(:value, :items) in db.authors.including((a) => a.books).get()) {
///   print('${value.name}: ${items.length} books');
/// }
/// ```
@immutable
final class IncludingQuery<T extends Object, I extends Object> {
  final TableReads<T> _session;
  final ReverseShape<I> _reverse;
  final List<T> Function() _read;
  final List<T> Function(int count) _readFirst;
  static const String _alias = 'r';

  /// The rows [_read] reads from the table of [_session], with the rows of
  /// [_reverse]; [_readFirst] reads the first rows only.
  @internal
  const IncludingQuery({required this._session, required this._reverse, required this._read, required this._readFirst});

  /// Every row, with the rows of the relation that relate to it, in the
  /// order they were inserted.
  List<Included<T, I>> get() => _load(_read());

  /// The first row, with the rows of the relation, or `null`.
  Included<T, I>? first() => _load(_readFirst(1)).firstOrNull;

  /// The one row, with the rows of the relation, or `null`.
  ///
  /// Throws a [DatabaseManyRowsError] when several rows match.
  Included<T, I>? one() {
    final rows = _readFirst(2);
    if (rows.length > 1) {
      throw DatabaseManyRowsError(_session.tableName);
    }
    return _load(rows).firstOrNull;
  }

  /// The rows now, then again after each write of the tables of either
  /// side, as `Query.stream` does.
  Stream<List<Included<T, I>>> stream({bool isDistinct = true}) => followedRows(
    isDistinct: isDistinct,
    owner: _session.owner,
    tables: {
      ..._session.tree.tables,
      ...TableTree.of(shape: _reverse.source, alias: _alias).tables,
    },
    read: get,
  );

  List<Included<T, I>> _load(List<T> rows) {
    if (rows.isEmpty) return const [];
    final keys = [for (final row in rows) _session.encodedKeyOf(row)];
    final tree = TableTree.of(shape: _reverse.source, alias: _alias);
    final link = ColumnRef(alias: _alias, name: _reverse.column);
    final statement = SqlStatement()
      ..write('SELECT ')
      ..writeColumn(link)
      ..write(', ');
    tree.writeColumns(statement);
    statement.write(' FROM ');
    tree.writeFrom(statement);
    statement.write(' WHERE ');
    Conjunction([
      Membership(column: link, values: {...keys}.toList()),
      ?visibilityOf(shape: _reverse.source, alias: _alias, scope: RowScope.live, now: _session.owner.now()),
    ]).writeTo(statement);
    final order = _reverse.source.rowColumns;
    for (var index = 0; index < order.length; index++) {
      statement
        ..write(index == 0 ? ' ORDER BY ' : ', ')
        ..writeColumn(ColumnRef(alias: _alias, name: order[index]));
    }
    final loader = RowLoader(statements: _session.statements, skipped: const {});
    final found = _session.readRows(statement);
    final loaded = loader.load(
      rows: found,
      trees: [PlacedTree(tree: tree, base: 1)],
    );
    final groups = <Object, List<I>>{};
    for (final row in found) {
      (groups[row[0]!] ??= <I>[]).add(_reverse.source.read(RowValues(row), 1, loaded));
    }
    return [
      for (var index = 0; index < rows.length; index++)
        Included(value: rows[index], items: List.unmodifiable(groups[keys[index]] ?? const [])),
    ];
  }
}
