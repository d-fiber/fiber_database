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

import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/query/order_term.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:meta/meta.dart';

/// What a query has gathered so far: its condition, its order, and how
/// many rows it skips and keeps.
@internal
@immutable
final class QueryState {
  /// The condition every row meets, or `null` for every row.
  final Condition? condition;

  /// The columns the rows are ordered by, the first one first.
  final List<OrderTerm> order;

  /// How many rows the query keeps at most, or `null` for every row.
  final int? limit;

  /// How many rows the query skips first, or `null` for none.
  final int? offset;

  /// The lists the query does not load.
  final Set<ListShape<Object>> skipped;

  /// The rows it reads: the live ones, or those a soft delete kept aside.
  final RowScope scope;

  /// The state of a query of every row, in no order.
  const QueryState({
    this.condition,
    this.order = const [],
    this.limit,
    this.offset,
    this.skipped = const {},
    this.scope = RowScope.live,
  });

  /// Whether [limit] or [offset] narrows the rows.
  bool get isNarrowed => limit != null || offset != null;

  /// This state with [also] added to its condition.
  QueryState narrowedBy(Condition also) => QueryState(
    condition: switch (condition) {
      final current? => current & also,
      null => also,
    },
    order: order,
    limit: limit,
    offset: offset,
    skipped: skipped,
    scope: scope,
  );

  /// This state ordered by [term] after its current order.
  QueryState orderedBy(OrderTerm term) => QueryState(
    condition: condition,
    order: [...order, term],
    limit: limit,
    offset: offset,
    skipped: skipped,
    scope: scope,
  );

  /// This state keeping [count] rows at most.
  QueryState limitedTo(int count) =>
      QueryState(condition: condition, order: order, limit: count, offset: offset, skipped: skipped, scope: scope);

  /// This state reading at most [count] rows, or fewer when its own limit
  /// is lower.
  QueryState limitedToAtMost(int count) => switch (limit) {
    final current? when current <= count => this,
    _ => limitedTo(count),
  };

  /// This state skipping [count] rows first.
  QueryState offsetBy(int count) =>
      QueryState(condition: condition, order: order, limit: limit, offset: count, skipped: skipped, scope: scope);

  /// This state reading the rows of [scope].
  QueryState scoped(RowScope scope) =>
      QueryState(condition: condition, order: order, limit: limit, offset: offset, skipped: skipped, scope: scope);

  /// This state not loading [list].
  QueryState skipping(ListShape<Object> list) => QueryState(
    condition: condition,
    order: order,
    limit: limit,
    offset: offset,
    skipped: {...skipped, list},
    scope: scope,
  );
}
