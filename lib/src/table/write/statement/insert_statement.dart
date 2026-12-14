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

import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// `INSERT INTO table (columns) VALUES (...) RETURNING returning`, its
/// values bound as plain `?` in the order of [columns], with no
/// `RETURNING` when [returning] is empty.
@internal
SqlStatement insertStatementOf({
  required String table,
  required List<String> columns,
  required List<String> returning,
}) {
  final statement = SqlStatement()
    ..write('INSERT INTO ')
    ..writeIdentifier(table);
  if (columns.isEmpty) {
    statement.write(' DEFAULT VALUES');
  } else {
    statement
      ..write(' (')
      ..writeIdentifiers(columns)
      ..write(') VALUES (')
      ..write(List.filled(columns.length, '?').join(', '))
      ..write(')');
  }
  if (returning.isNotEmpty) {
    statement
      ..write(' RETURNING ')
      ..writeIdentifiers(returning);
  }
  return statement;
}
