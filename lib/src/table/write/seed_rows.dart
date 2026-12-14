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
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:fiber_database/src/table/write/link_writer.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';
import 'package:fiber_database/src/table/write/statement/insert_statement.dart';
import 'package:fiber_database/src/table/write/statement/write_plan.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:sqlite3/common.dart';

/// Inserts [drafts] in the table of [shape], with their lists, for the
/// migration that runs a `@Seed`, inside its transaction.
///
/// Throws a [DatabaseWriteRejectedError] when a draft breaks a rule of a
/// field, and the error of the database when it refuses a draft, which
/// both fail the migration.
void seedRows<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>({
  required CommonDatabase database,
  required TableShape<T, K, W, U, D> shape,
  required List<D> drafts,
}) {
  final plan = WritePlan(shape);
  final now = DateTime.now();
  final statements = StatementCache(() => database);
  final statement = statements.kept(
    insertStatementOf(table: shape.name, columns: plan.insertColumns, returning: shape.columns).text,
  );
  final links = LinkWriter(statements: statements, lists: shape.lists);
  try {
    for (final draft in drafts) {
      final values = plan.insertValues(draft: draft, now: now);
      if (plan.check(values: values, columns: plan.insertColumns) case final violation?) {
        throw DatabaseWriteRejectedError(table: shape.name, conflict: WriteConflict.invalid, violation: violation);
      }
      final row = RowValues(statement.select(values).rows.single);
      if (shape.writeDraftLists case final lists?) {
        final stored = shape.storedDraft(row, draft);
        links.write(owner: shape.encodeKey(shape.keyOf(stored)).single, items: lists(draft), isReplacing: false);
      }
    }
  } finally {
    statements.close();
  }
}
