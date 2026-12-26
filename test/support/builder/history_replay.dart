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

import 'package:fiber_database/schema_history.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

/// A database in memory, with foreign keys on as `Database` opens it,
/// on which the SQL steps of [history] up to [version] ran, each one in a
/// transaction as a migration runs it.
///
/// Throws a [StateError] for a step written by hand, which only the module
/// can run.
Database replayed({required ModuleHistory history, int? version}) {
  final database = sqlite3.openInMemory()..execute('PRAGMA foreign_keys = ON');
  replayOn(database: database, history: history, from: 0, to: version ?? history.versions.length);
  return database;
}

/// Runs on [database] the SQL steps of [history] that bring it from the
/// version [from] to the version [to], with the foreign keys off as a
/// migration runs them.
void replayOn({required Database database, required ModuleHistory history, required int from, required int to}) {
  for (final version in history.versions.sublist(from, to)) {
    final step = version.step;
    if (step is! SqlSchemaStep) {
      throw StateError('Version ${version.version} is written by hand.');
    }
    final isForeignKeysOn = database.select('PRAGMA foreign_keys').single.values.first == 1;
    if (isForeignKeysOn) database.execute('PRAGMA foreign_keys = OFF');
    database.execute('BEGIN');
    step.statements.forEach(database.execute);
    database.execute('COMMIT');
    if (isForeignKeysOn) database.execute('PRAGMA foreign_keys = ON');
  }
}

/// The schema of [database] as SQLite describes it, table by table: each
/// column with its type, its constraints and its default, each index with
/// its column, whether it is unique and whether it is partial, and each reference, sorted so that
/// two databases with the same schema give the same text whatever the
/// order of their statements. Only the tables whose name starts with
/// [prefix] are described.
List<String> schemaOf({required CommonDatabase database, String prefix = ''}) {
  final tables = database
      .select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND "
        "name NOT LIKE 'sqlite_%' AND substr(name, 1, ?) = ? ORDER BY name",
        [prefix.length, prefix],
      )
      .map((row) => row['name']! as String)
      .toList();
  return [
    for (final table in tables) ...[
      'table $table',
      for (final column in database.select('PRAGMA table_info("$table")')) _column(column),
      ...[
        for (final index in database.select('PRAGMA index_list("$table")'))
          if (index['origin'] == 'c') _index(database: database, index: index),
      ]..sort(),
      for (final reference in database.select('PRAGMA foreign_key_list("$table")')) _reference(reference),
    ],
  ];
}

String _column(Row column) =>
    '  column ${column['name']} ${column['type']} '
    'notnull=${column['notnull']} pk=${column['pk']} '
    'default=${column['dflt_value']}';

String _index({required CommonDatabase database, required Row index}) {
  final columns = database.select('PRAGMA index_info("${index['name']}")').map((column) => column['name']).toList();
  return '  index ${index['name']} unique=${index['unique']}'
      '${index['partial'] == 1 ? ' partial' : ''} on '
      '${columns.join(',')}';
}

String _reference(Row reference) =>
    '  references ${reference['table']}.${reference['to']} from '
    '${reference['from']} on delete ${reference['on_delete']}';

/// The schema of the last version of [history], as a new install that
/// creates its tables at once would have it.
List<String> schemaOfLastVersion(ModuleHistory history) {
  final database = sqlite3.openInMemory();
  try {
    for (final table in history.versions.last.tables) {
      table.createStatements.forEach(database.execute);
    }
    return schemaOf(database: database);
  } finally {
    database.close();
  }
}
