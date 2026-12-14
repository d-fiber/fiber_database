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

import 'package:fiber_database/src/schema/version/schema_version.dart';
import 'package:sqlite3/sqlite3.dart';

/// The tables each of [statements] reads, as SQLite plans it on a database
/// in memory created from [version]: the tables of the models, of their
/// lists, behind a view, or behind an index that alone answers, sorted by
/// name, for the streams that read the statement again when one of them
/// changes.
///
/// The plan names each table it opens by its root page, so that neither
/// the case of the SQL, nor a view, a `WITH` or an alias hides a table. A
/// search table is read through its own module, and stands for the table
/// whose text it indexes.
Map<String, List<String>> readTablesOf({required SchemaVersion version, required Iterable<String> statements}) {
  final database = sqlite3.openInMemory();
  try {
    for (final table in version.tables) {
      table.createStatements.forEach(database.execute);
    }
    for (final view in version.views) {
      database.execute(view.createSql);
    }
    final pages = <int, String>{};
    final virtual = <String>[];
    for (final row in database.select(
      'SELECT name, tbl_name, rootpage, sql FROM sqlite_master WHERE type '
      "IN ('table', 'index')",
    )) {
      final page = row['rootpage'] as int? ?? 0;
      final table = row['tbl_name'] as String;
      if (page > 0) {
        pages[page] = table;
      } else if ('${row['sql']}'.startsWith('CREATE VIRTUAL TABLE')) {
        virtual.add(table);
      }
    }
    return {for (final sql in statements) sql: _tablesOf(database: database, sql: sql, pages: pages, virtual: virtual)};
  } finally {
    database.close();
  }
}

List<String> _tablesOf({
  required Database database,
  required String sql,
  required Map<int, String> pages,
  required List<String> virtual,
}) {
  final tables = <String>{};
  final statement = database.prepare('EXPLAIN $sql');
  try {
    for (final row in statement.select(List<Object?>.filled(statement.parameterCount, null))) {
      if (row['opcode'] != 'OpenRead') continue;
      if (pages[row['p2']] case final table? when !table.startsWith('sqlite_')) {
        tables.add(table);
      }
    }
  } finally {
    statement.close();
  }
  for (final table in virtual) {
    if (!table.endsWith('_search')) continue;
    if (!RegExp('\\b${RegExp.escape(table)}\\b', caseSensitive: false).hasMatch(sql)) {
      continue;
    }
    tables.add(table.substring(0, table.length - '_search'.length));
  }
  final shadows = {
    for (final table in virtual)
      for (final part in const ['data', 'idx', 'docsize', 'config', 'content']) '${table}_$part',
  };
  return tables.where((table) => !shadows.contains(table)).toList()..sort();
}
