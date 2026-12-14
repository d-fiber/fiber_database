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
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/column_scope.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:meta/meta.dart';

/// Picks a list of related rows from the typed columns of a query, such as
/// the list a query does not load.
typedef ListPick<W extends Where<W>> = ListColumn<W, Object?> Function(W o);

/// The column of a `List` of another `@Table` model, such as the tags of a
/// book, to keep the rows one item of whose list meets a condition.
///
/// [R] is the `where` of the query, and [C] the typed columns of the items.
///
/// ```dart
/// db.books.where((b) => b.tags.any((t) => t.label.eq('novel')));
/// ```
final class ListColumn<R extends Object, C extends Where<C>> {
  final ColumnScope<R> _scope;

  /// The list, as the reads know it.
  @internal
  final ListShape<Object> list;
  final WhereFactory<C> _create;

  /// The list `list` of the table of `scope`, whose items have the typed
  /// columns `create` builds.
  ListColumn({required this._scope, required this.list, required this._create});

  /// Adds the condition that at least one item of the list meets every
  /// condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  R any(Filter<C> filter) {
    final alias = '${_scope.alias}_${list.segment}';
    final links = '${alias}_0';
    final items = _create(alias);
    items.scope.bind(root: items, conditions: [], clock: _scope.clock);
    filter(items);
    final conditions = items.scope.conditions;
    if (conditions.isEmpty) {
      throw DatabaseEmptyFilterError();
    }
    final tree = TableTree.of(shape: list.target, alias: alias);
    return _scope.add(
      InSubquery(
        column: ColumnRef(alias: _scope.alias, name: list.ownerKey),
        select: (statement) {
          statement
            ..writeColumn(ColumnRef(alias: links, name: list.owner))
            ..write(' FROM ')
            ..writeIdentifier(list.table)
            ..write(' AS ')
            ..writeIdentifier(links)
            ..write(', ');
          tree.writeFrom(statement);
        },
        condition: Conjunction([
          ColumnComparison(
            column: tree.key,
            comparator: ComparisonOperator.equal,
            other: ColumnRef(alias: links, name: list.item),
          ),
          ...conditions,
        ]),
      ),
    );
  }
}
