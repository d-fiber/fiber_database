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
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/columns.dart';
import 'package:meta/meta.dart';

/// The conditions of a `where`, written on the typed columns of the table;
/// a row is kept when every condition holds.
///
/// ```dart
/// db.notes.where((o) => o.text.contains('dart')..pinnedAt.isNotNull());
/// ```
///
/// A filter that adds no condition throws a `DatabaseEmptyFilterError`, so
/// an empty filter never stands for every row by mistake.
typedef Filter<W extends Where<W>> = W Function(W o);

/// The typed columns of a table, on which a query writes its conditions:
/// the generated `<Model>Where` of each `@Table` model.
///
/// Each condition returns this same object, so the next one follows with
/// `..`. Every condition must hold, while [any] adds a group of which one
/// must, and [not] a group that must not all hold.
///
/// ```dart
/// final urgent = db.notes
///     .where(
///       (o) => o.priority.eq(Priority.high)
///         ..any((o) => o.pinnedAt.isNotNull()..text.startsWith('!')),
///     )
///     .get();
/// ```
base mixin Where<W extends Where<W>> on Columns<W> {
  /// A new, empty set of the same columns, for a group of [any] or [not].
  @protected
  W fresh();

  /// Adds the condition that at least one of the conditions [group] writes
  /// holds.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [group] writes none.
  W any(Filter<W> group) {
    final conditions = _grouped(group);
    return scope.add(conditions.length == 1 ? conditions.single : Disjunction(conditions));
  }

  /// Adds the condition that the conditions [group] writes do not all
  /// hold: a row where one is false, or unknown because a column is null,
  /// is kept.
  ///
  /// ```dart
  /// db.notes.where((o) => o.not((o) => o.text.contains('draft')));
  /// ```
  ///
  /// Throws a [DatabaseEmptyFilterError] when [group] writes none.
  W not(Filter<W> group) {
    final conditions = _grouped(group);
    return scope.add(Negation(conditions.length == 1 ? conditions.single : Conjunction(conditions)));
  }

  List<Condition> _grouped(Filter<W> group) {
    final inner = fresh();
    inner.scope.bind(root: inner, conditions: [], clock: scope.clock);
    group(inner);
    final conditions = inner.scope.conditions;
    if (conditions.isEmpty) {
      throw DatabaseEmptyFilterError();
    }
    return conditions;
  }
}
