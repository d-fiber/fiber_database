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
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/join/plan/join_rows.dart';
import 'package:fiber_database/src/table/join/plan/join_side.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/query/order_term.dart';
import 'package:fiber_database/src/table/read/placed_tree.dart';
import 'package:fiber_database/src/table/read/row_loader.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// What a join has gathered so far: its tables, its conditions, its order
/// and its bounds.
@internal
@immutable
final class JoinPlan {
  /// The tables of the module of the first table.
  final ModuleDatabase owner;

  /// The tables, the first one first.
  final List<JoinSide> sides;

  /// The condition of the rows, or `null` for every row.
  final Condition? condition;

  /// The columns the rows are ordered by.
  final List<OrderTerm> order;

  /// How many rows the join keeps at most, or `null` for every row.
  final int? limit;

  /// How many rows it skips first, or `null` for none.
  final int? offset;

  /// The lists it does not load.
  final Set<ListShape<Object>> skipped;

  /// The join of [sides] in [owner].
  const JoinPlan({
    required this.owner,
    required this.sides,
    this.condition,
    this.order = const [],
    this.limit,
    this.offset,
    this.skipped = const {},
  });

  /// The index of the first column of each table in a row.
  List<int> get bases {
    final bases = <int>[];
    var next = 0;
    for (final side in sides) {
      bases.add(next);
      next += side.tree.width;
    }
    return bases;
  }

  JoinPlan _copy({
    List<JoinSide>? sides,
    Condition? condition,
    List<OrderTerm>? order,
    int? limit,
    int? offset,
    Set<ListShape<Object>>? skipped,
  }) => JoinPlan(
    owner: owner,
    sides: sides ?? this.sides,
    condition: condition ?? this.condition,
    order: order ?? this.order,
    limit: limit ?? this.limit,
    offset: offset ?? this.offset,
    skipped: skipped ?? this.skipped,
  );

  /// This join with [side] joined after its tables.
  JoinPlan joining(JoinSide side) => _copy(sides: [...sides, side]);

  /// This join with [also] added to its condition.
  JoinPlan narrowedBy(Condition also) => _copy(
    condition: switch (condition) {
      final current? => current & also,
      null => also,
    },
  );

  /// This join ordered by [term] after its current order.
  JoinPlan orderedBy(OrderTerm term) => _copy(order: [...order, term]);

  /// This join keeping [count] rows at most.
  JoinPlan limitedTo(int count) => _copy(limit: count);

  /// This join skipping [count] rows first.
  JoinPlan offsetBy(int count) => _copy(offset: count);

  /// This join not loading [list].
  JoinPlan skipping(ListShape<Object> list) => _copy(skipped: {...skipped, list});

  /// The rows of this join, at most [atMost] when given.
  JoinRows read([int? atMost]) {
    final loader = RowLoader(statements: owner.statements, skipped: skipped);
    final statement = SqlStatement()..write('SELECT ');
    _writeColumns(statement);
    _writeRows(statement: statement, limit: _limitOf(atMost));
    final rows = loader.select(statement);
    final bases = this.bases;
    return JoinRows(
      rows: rows,
      loaded: loader.load(
        rows: rows,
        trees: [
          for (var index = 0; index < sides.length; index++) PlacedTree(tree: sides[index].tree, base: bases[index]),
        ],
      ),
    );
  }

  /// The rows of the first table, each one with the number of rows of the
  /// second table this join matched for it.
  JoinRows readCounts() {
    final loader = RowLoader(statements: owner.statements, skipped: skipped);
    final first = sides.first.tree;
    final statement = SqlStatement()..write('SELECT ');
    first.writeColumns(statement);
    statement
      ..write(', count(')
      ..writeColumn(sides[1].tree.key)
      ..write(')');
    _writeRows(statement: statement, limit: limit, group: first);
    final rows = loader.select(statement);
    return JoinRows(
      rows: rows,
      loaded: loader.load(
        rows: rows,
        trees: [PlacedTree(tree: first, base: 0)],
      ),
    );
  }

  /// How many rows this join reads.
  int count() {
    final statement = SqlStatement()..write('SELECT count(*) FROM (SELECT 1');
    _writeRows(statement: statement, limit: limit);
    statement.write(')');
    return _value(statement)! as int;
  }

  /// Whether this join reads at least one row.
  bool exists() {
    final statement = SqlStatement()..write('SELECT EXISTS (SELECT 1');
    _writeRows(statement: statement, limit: _limitOf(1));
    statement.write(')');
    return _value(statement) == 1;
  }

  /// The rows [read] returns, read again after each write of the tables
  /// of this join.
  Stream<List<R>> follow<R>(List<R> Function() read, {bool isDistinct = true}) => followedRows(
    owner: owner,
    tables: {for (final side in sides) ...side.tree.tables},
    read: read,
    isDistinct: isDistinct,
  );

  int? _limitOf(int? atMost) {
    final current = limit;
    if (atMost == null || (current != null && current <= atMost)) {
      return current;
    }
    return atMost;
  }

  Object? _value(SqlStatement statement) =>
      owner.statements.select(sql: statement.text, parameters: statement.parameters).rows.single.single;

  void _writeColumns(SqlStatement statement) {
    for (var index = 0; index < sides.length; index++) {
      if (index > 0) {
        statement.write(', ');
      }
      sides[index].tree.writeColumns(statement);
    }
  }

  void _writeRows({required SqlStatement statement, required int? limit, TableTree? group}) {
    statement.write(' FROM ');
    final conditions = <Condition>[];
    for (final side in sides) {
      final tree = side.tree;
      final on = side.on;
      if (on == null) {
        tree.writeFrom(statement);
        continue;
      }
      if (!side.isOptional) {
        statement.write(' JOIN ');
        tree.writeFrom(statement);
        conditions.add(on);
        continue;
      }
      statement.write(' LEFT JOIN ');
      final related = {for (final node in tree.nodes.skip(1)) node.alias};
      if (on.aliases.any(related.contains)) {
        statement.write('(');
        tree.writeFrom(statement);
        statement.write(') ON ');
        on.writeTo(statement);
        continue;
      }
      tree.writeRoot(statement);
      statement.write(' ON ');
      on.writeTo(statement);
      tree.writeJoins(statement: statement, isOptional: true);
    }
    if (condition case final condition?) {
      conditions.add(condition);
    }
    if (conditions.isNotEmpty) {
      statement.write(' WHERE ');
      (conditions.length == 1 ? conditions.single : Conjunction(conditions)).writeTo(statement);
    }
    if (group != null) {
      statement
        ..write(' GROUP BY ')
        ..writeColumn(group.key);
    }
    for (var index = 0; index < order.length; index++) {
      final term = order[index];
      statement
        ..write(index == 0 ? ' ORDER BY ' : ', ')
        ..writeColumn(term.column)
        ..write(term.isDescending ? ' DESC' : ' ASC');
    }
    if (limit != null || offset != null) {
      statement
        ..write(' LIMIT ')
        ..writeParameter(limit ?? -1);
    }
    if (offset case final offset?) {
      statement
        ..write(' OFFSET ')
        ..writeParameter(offset);
    }
  }
}

/// The one condition of [conditions], or all of them joined by `AND`.
///
/// Throws a [DatabaseEmptyFilterError] when [conditions] is empty.
@internal
Condition conditionOf(List<Condition> conditions) => switch (conditions) {
  [] => throw DatabaseEmptyFilterError(),
  [final single] => single,
  _ => Conjunction(List.unmodifiable(conditions)),
};

/// Reads the model of [shape], the table called [alias] in a join, or
/// `null` when the row holds no row of it, for a `leftJoin`.
@internal
NodeReader<T?> optionalReader<T extends Object>({required NodeShape<T> shape, required String alias}) {
  final key = TableTree.of(shape: shape, alias: alias).root.keyIndex;
  return (row, at, loaded) => row.isNull(at + key) ? null : shape.read(row, at, loaded);
}
