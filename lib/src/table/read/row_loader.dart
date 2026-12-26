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
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/read/loaded.dart';
import 'package:fiber_database/src/table/read/placed_tree.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:meta/meta.dart';

/// Runs the statements of a read: the rows, then their lists.
///
/// One query per list for every row at once keeps the cost of a read the
/// same whatever its number of rows.
@internal
final class RowLoader {
  /// The statements of the reads.
  final StatementCache statements;

  /// The lists a query asked not to load, read as empty.
  final Set<ListShape<Object>> skipped;

  /// The models built by this read, by table and key: a row related to
  /// many rows, such as the author of a hundred books, is built once and
  /// shared.
  final Map<Object, Map<Object, Object>> _decoded = {};

  /// A loader reading through [statements], that skips the lists of
  /// [skipped].
  RowLoader({required this.statements, required this.skipped});

  /// The rows [statement] selects.
  List<List<Object?>> select(SqlStatement statement) =>
      statements.select(sql: statement.text, parameters: statement.parameters).rows;

  /// The lists of the models of [rows], whose tables [trees] place.
  Loaded load({required List<List<Object?>> rows, required List<PlacedTree> trees}) {
    if (rows.isEmpty) return Loaded.none;
    final owners = <ListShape<Object>, Set<Object>>{};
    for (final placed in trees) {
      for (final node in placed.tree.nodes) {
        for (final list in node.shape.lists) {
          if (skipped.contains(list)) continue;
          final keys = owners[list] ??= {};
          final index = placed.base + node.keyIndex;
          for (final row in rows) {
            if (row[index] case final Object key) {
              keys.add(key);
            }
          }
        }
      }
    }
    if (owners.isEmpty) return Loaded(groups: const {}, decoded: _decoded);
    return Loaded(
      groups: {for (final MapEntry(key: list, value: keys) in owners.entries) list: _groups(list: list, keys: keys)},
      decoded: _decoded,
    );
  }

  /// The items of [list] for the owners [keys], with their own lists.
  Map<Object, List<Object>> _groups({required ListShape<Object> list, required Set<Object> keys}) {
    if (keys.isEmpty) return const {};
    final text = _ListText.of(list);
    final statement = SqlStatement()..write(text.head);
    Membership(column: text.owner, values: [...keys]).writeTo(statement);
    statement.write(text.tail);
    final rows = select(statement);
    return list.group(
      rows: rows,
      loaded: load(
        rows: rows,
        trees: [PlacedTree(tree: text.tree, base: 1)],
      ),
    );
  }
}

/// The text of the read of the items of one list, around the keys of the
/// owners, written once per list since only the keys change.
final class _ListText {
  static final Expando<_ListText> _all = Expando('the text of a list');
  static const String _links = 'j';

  /// The tree of the items.
  final TableTree tree;

  /// The column of the key of the owner.
  final ColumnRef owner;

  /// The text before the membership of the owners.
  final String head;

  /// The text after the membership of the owners.
  final String tail;

  _ListText._({required this.tree, required this.owner, required this.head, required this.tail});

  /// The text of [list], written at the first call.
  factory _ListText.of(ListShape<Object> list) => _all[list] ??= _ListText._write(list);

  factory _ListText._write(ListShape<Object> list) {
    final tree = TableTree.of(shape: list.target, alias: 'l');
    final owner = ColumnRef(alias: _links, name: list.owner);
    final head = SqlStatement()
      ..write('SELECT ')
      ..writeColumn(owner)
      ..write(', ');
    tree.writeColumns(head);
    head
      ..write(' FROM ')
      ..writeIdentifier(list.table)
      ..write(' AS ')
      ..writeIdentifier(_links)
      ..write(', ');
    tree.writeFrom(head);
    head
      ..write(' WHERE ')
      ..writeColumn(tree.key)
      ..write(' = ')
      ..writeColumn(ColumnRef(alias: _links, name: list.item))
      ..write(' AND ');
    final tail = SqlStatement()
      ..write(' ORDER BY ')
      ..writeColumn(owner)
      ..write(', ')
      ..writeColumn(const ColumnRef(alias: _links, name: ListShape.position));
    return _ListText._(tree: tree, owner: owner, head: head.text, tail: tail.text);
  }
}
