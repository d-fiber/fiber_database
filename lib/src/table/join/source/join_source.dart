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
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:meta/meta.dart';

/// A table as a join reads it: its shape, the builder of its typed
/// columns, and the tables of the module it belongs to.
@internal
@immutable
final class JoinSource<T extends Object, W extends Where<W>> {
  /// The tables of the module.
  final ModuleDatabase owner;

  /// What a read knows of the table.
  final NodeShape<T> shape;

  /// Builds the typed columns of the table.
  final WhereFactory<W> where;

  /// The table of [shape] in [owner], whose typed columns [where] builds.
  const JoinSource({required this.owner, required this.shape, required this.where});

  /// The typed columns of the table called [alias], whose conditions go to
  /// [conditions].
  W columns({required String alias, required List<Condition> conditions}) {
    final columns = where(alias);
    columns.scope.bind(root: columns, conditions: conditions, clock: owner.lease.clock);
    return columns;
  }
}
