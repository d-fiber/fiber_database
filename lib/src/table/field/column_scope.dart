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
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:meta/meta.dart';

/// Where the typed columns of a `where` write their conditions.
///
/// The generated typed columns take it from the `where` that holds them;
/// an app never builds one.
final class ColumnScope<R extends Object> {
  /// The alias of the table in the query.
  final String alias;

  /// What starts the name of each column: the column of an embedded
  /// object followed by `_`, empty for the table itself.
  final String prefix;

  /// The column that holds the key of the related row, for the columns of
  /// a relation, else `null`.
  final ColumnRef? link;

  /// The key of the related table, for the columns of a relation.
  final String? _key;
  final _Root<R> _root;

  /// The scope of the root columns of the table called [alias], given its
  /// conditions and its root by the query that reads it.
  ColumnScope(this.alias) : prefix = '', link = null, _key = null, _root = _Root<R>();

  ColumnScope._({
    required this.alias,
    required this.prefix,
    required this.link,
    required this._key,
    required this._root,
  });

  /// Binds this scope to [root], the `where` each condition returns,
  /// whose conditions go to [conditions], in a query whose rows expire by
  /// the time [clock] tells.
  @internal
  void bind({required R root, required List<Condition> conditions, DatabaseClock clock = systemClock}) => _root
    ..value = root
    ..conditions = conditions
    ..clock = clock;

  /// The clock of the query, which tells which rows expired.
  @internal
  DatabaseClock get clock => _root.clock;

  /// The conditions written so far, in order.
  @internal
  List<Condition> get conditions => List.unmodifiable(_root.conditions);

  /// Adds [condition], and returns the root `where` for the next one.
  @internal
  R add(Condition condition) {
    _root.conditions.add(condition);
    return _root.value;
  }

  /// The column [name] of this scope, its prefix added.
  ///
  /// The key of a related row is read from the column that holds it, which
  /// spares a join.
  @internal
  ColumnRef column(String name) =>
      name == _key && prefix.isEmpty ? link! : ColumnRef(alias: alias, name: '$prefix$name');

  /// The scope of the row related through [segment], whose key [key]
  /// the column [column] holds.
  @internal
  ColumnScope<R> joined({required String segment, required String column, required String key}) => ColumnScope._(
    alias: '${alias}_$segment',
    prefix: '',
    link: ColumnRef(alias: alias, name: '$prefix$column'),
    key: key,
    root: _root,
  );

  /// The scope of the object embedded in the columns that start with
  /// [column], followed by `_`.
  @internal
  ColumnScope<R> embedded(String column) =>
      ColumnScope._(alias: alias, prefix: '$prefix${column}_', link: link, key: null, root: _root);
}

/// The `where` of a query and its conditions, shared by every scope of the
/// query.
final class _Root<R extends Object> {
  late R value;
  late List<Condition> conditions;
  DatabaseClock clock = systemClock;
}
