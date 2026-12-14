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
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/read/row_scope.dart';
import 'package:fiber_database/src/table/read/row_source.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The reads of one table whose model is [T], which the queries built on
/// a query run through.
@internal
abstract interface class TableReads<T extends Object> implements RowSource {
  /// The tables of the module this table belongs to, whose lease the
  /// reads go through.
  ModuleDatabase get owner;

  /// The database of the lease.
  CommonDatabase get database;

  /// The statements of the lease, through which a read runs.
  StatementCache get statements;

  /// The table and the rows it relates to, as a read joins them.
  TableTree get tree;

  /// The name of the table.
  String get tableName;

  /// The key of [row], as stored, for a key of one column.
  Object encodedKeyOf(T row);

  /// The rows [statement] selects, every column of [tree] in order, as
  /// models, without the lists of [skipped].
  List<T> read({
    required SqlStatement statement,
    Set<ListShape<Object>> skipped = const {},
    void Function(List<List<Object?>> rows)? raw,
  });

  /// The condition of the rows a query of [scope] reads now, or `null`.
  Condition? visibility([RowScope scope = RowScope.live]);
}
