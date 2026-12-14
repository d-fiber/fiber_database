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

import 'package:fiber_database/src/database/clock/database_clock.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:meta/meta.dart';

/// The condition the rows of [shape], the table called [alias] in a query,
/// meet to be read in [scope] at [now]: not deleted by a soft delete, or
/// deleted for [RowScope.trashed], and not expired. `null` for a table
/// that keeps every row.
@internal
Condition? visibilityOf({
  required NodeShape<Object> shape,
  required String alias,
  required RowScope scope,
  required DateTime now,
}) {
  final conditions = [
    if (shape.isSoftDelete)
      NullCheck(
        column: ColumnRef(alias: alias, name: NodeShape.deletedColumn),
        isNull: scope == RowScope.live,
      ),
    if (shape.expiry case final expiry?)
      Comparison(
        column: ColumnRef(alias: alias, name: expiry.column),
        comparator: ComparisonOperator.greater,
        value: expiry.cutoff(now),
      ),
  ];
  return switch (conditions) {
    [] => null,
    [final single] => single,
    _ => Conjunction(conditions),
  };
}

/// The live rows of [shape], the table called [alias] in a query, as
/// [visibilityOf] gives them at the time each statement is written, for a
/// query kept and run again later, such as a join or a filter on a
/// reverse relation. `null` for a table that keeps every row.
@internal
Condition? liveRowsOf({required NodeShape<Object> shape, required String alias, required DatabaseClock clock}) {
  if (shape.expiry == null) {
    return visibilityOf(shape: shape, alias: alias, scope: RowScope.live, now: clock());
  }
  return Deferred(
    build: () => visibilityOf(shape: shape, alias: alias, scope: RowScope.live, now: clock())!,
    aliases: {alias},
  );
}

/// [condition] and [also] both, either of them alone, or `null`.
@internal
Condition? bothOf({required Condition? condition, required Condition? also}) {
  if (condition == null) return also;
  if (also == null) return condition;
  return Conjunction([condition, also]);
}
