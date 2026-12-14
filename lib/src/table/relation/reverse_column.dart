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
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/column_scope.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/relation/reverse_link.dart';
import 'package:fiber_database/src/table/relation/reverse_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';

/// The column of a reverse relation, such as the books of an author: to
/// keep the authors one of whose books meets a condition, or to load the
/// books with `including`.
///
/// [R] is the `where` of the query, [C] the typed columns of the rows of
/// the relation, and [I] their model.
///
/// ```dart
/// db.authors.where((a) => a.books.any((b) => b.pages.gt(300)));
/// db.authors.all.including((a) => a.books).get();
/// ```
final class ReverseColumn<R extends Object, C extends Where<C>, I extends Object> implements ReverseLink<I> {
  final ColumnScope<R> _scope;
  @override
  final ReverseShape<I> reverse;
  final WhereFactory<C> _create;

  /// The relation [reverse] of the table of `scope`, whose rows have the
  /// typed columns `create` builds.
  ReverseColumn({required this._scope, required this.reverse, required this._create});

  /// Adds the condition that at least one row of the relation meets every
  /// condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  R any(Filter<C> filter) {
    final alias = '${_scope.alias}_reverse_${reverse.column}';
    final rows = _create(alias);
    rows.scope.bind(root: rows, conditions: [], clock: _scope.clock);
    filter(rows);
    final conditions = rows.scope.conditions;
    if (conditions.isEmpty) {
      throw DatabaseEmptyFilterError();
    }
    final tree = TableTree.of(shape: reverse.source, alias: alias);
    final visible = liveRowsOf(shape: reverse.source, alias: alias, clock: _scope.clock);
    return _scope.add(
      InSubquery(
        column: ColumnRef(alias: _scope.alias, name: reverse.ownerKey),
        select: (statement) {
          statement
            ..writeColumn(ColumnRef(alias: alias, name: reverse.column))
            ..write(' FROM ');
          tree.writeFrom(statement);
        },
        condition: Conjunction([...conditions, ?visible]),
      ),
    );
  }
}
