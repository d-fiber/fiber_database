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

import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/read/tree_node.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// A table and every row it relates to, read together: the order of their
/// columns in a row, and the aliases the query gives them.
///
/// The columns of the table come first, then for each relation, in order,
/// the columns of the related table and of the rows it relates to, depth
/// first, as the generated code reads them.
@internal
@immutable
final class TableTree {
  static final Expando<Map<String, TableTree>> _trees = Expando('the trees of a table');

  /// The table itself.
  final TreeNode root;

  /// Every table of the tree, the root first, depth first.
  final List<TreeNode> nodes;

  /// How many columns the tree reads.
  final int width;

  /// Every table a read of this tree reads: its own tables, the tables of
  /// its lists and of their items.
  late final Set<String> tables = _collectTables();

  TableTree._({required this.root, required this.nodes, required this.width});

  /// The tree of [shape] called [alias] in its query, built once.
  factory TableTree.of({required NodeShape<Object> shape, required String alias}) {
    final trees = _trees[shape] ??= {};
    return trees[alias] ??= TableTree._build(shape: shape, alias: alias);
  }

  factory TableTree._build({required NodeShape<Object> shape, required String alias}) {
    final nodes = <TreeNode>[];
    int visit({
      required NodeShape<Object> shape,
      required String alias,
      required int offset,
      required RelationShape? link,
      required TreeNode? parent,
    }) {
      final node = TreeNode(
        shape: shape,
        alias: alias,
        offset: offset,
        keyIndex: offset + shape.columns.indexOf(shape.key),
        link: link,
        parent: parent,
        isOptional: (link?.isNullable ?? false) || (parent?.isOptional ?? false),
      );
      nodes.add(node);
      var next = offset + shape.columns.length;
      for (final relation in shape.relations) {
        next = visit(
          shape: relation.target,
          alias: '${alias}_${relation.segment}',
          offset: next,
          link: relation,
          parent: node,
        );
      }
      return next;
    }

    final width = visit(shape: shape, alias: alias, offset: 0, link: null, parent: null);
    return TableTree._(root: nodes.first, nodes: List.unmodifiable(nodes), width: width);
  }

  /// The key of the root table.
  ColumnRef get key => ColumnRef(alias: root.alias, name: root.shape.key);

  /// Writes every column of the tree, qualified by its alias, in order.
  void writeColumns(SqlStatement statement) {
    var isFirst = true;
    for (final node in nodes) {
      for (final column in node.shape.columns) {
        if (!isFirst) {
          statement.write(', ');
        }
        statement.writeColumn(ColumnRef(alias: node.alias, name: column));
        isFirst = false;
      }
    }
  }

  /// Writes the tables of the tree: the root and its alias, then a join
  /// per related row, `LEFT` for the rows that may be missing.
  void writeFrom(SqlStatement statement) {
    writeRoot(statement);
    writeJoins(statement: statement);
  }

  /// Writes the root table and its alias.
  void writeRoot(SqlStatement statement) => statement
    ..writeIdentifier(root.shape.name)
    ..write(' AS ')
    ..writeIdentifier(root.alias);

  /// Writes a join per related row, each one `LEFT` when [isOptional], for
  /// a tree whose root may be missing, else for the rows that may be.
  void writeJoins({required SqlStatement statement, bool isOptional = false}) {
    for (final node in nodes.skip(1)) {
      final link = node.link!;
      statement
        ..write(isOptional || node.isOptional ? ' LEFT JOIN ' : ' JOIN ')
        ..writeIdentifier(node.shape.name)
        ..write(' AS ')
        ..writeIdentifier(node.alias)
        ..write(' ON ')
        ..writeColumn(ColumnRef(alias: node.alias, name: node.shape.key))
        ..write(' = ')
        ..writeColumn(ColumnRef(alias: node.parent!.alias, name: link.column));
    }
  }

  Set<String> _collectTables() {
    final tables = <String>{};
    void collect(NodeShape<Object> shape) {
      if (!tables.add(shape.name)) return;
      for (final relation in shape.relations) {
        collect(relation.target);
      }
      for (final list in shape.lists) {
        tables.add(list.table);
        collect(list.target);
      }
    }

    collect(root.shape);
    return Set.unmodifiable(tables);
  }
}
