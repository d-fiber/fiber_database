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

import 'dart:convert';
import 'dart:developer' as developer;

import 'package:fiber_database/src/database/module/module_versions.dart';
import 'package:fiber_database/src/devtools/query_log.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:flutter/foundation.dart';
import 'package:sqlite3/common.dart';

/// The app database, or `null` while it is closed.
typedef DatabaseOf = CommonDatabase? Function();

/// The inspector of the app database.
@internal
final DatabaseInspector databaseInspector = DatabaseInspector._();

/// The data the DevTools extension of `database` shows, available in debug
/// mode only:
///
/// - `ext.database.modules`: the modules, their versions, their
///   tables and the number of rows of each one;
/// - `ext.database.rows`: a page of the rows of a table, with the
///   parameters `table`, `offset` and `limit`;
/// - `ext.database.queries`: the last statements of the typed tables
///   with their timings, turned on with `enable=true` and emptied with
///   `clear=true`.
@internal
final class DatabaseInspector {
  bool _isRegistered = false;

  /// The prefix of the names of the service extensions.
  static const String prefix = 'ext.database';

  /// The most rows a page gives.
  static const int maxPage = 500;

  DatabaseInspector._();

  /// Makes the database of [databaseOf] visible to DevTools, in debug mode.
  void register(DatabaseOf databaseOf) {
    if (!kDebugMode || _isRegistered) return;
    _isRegistered = true;
    developer.registerExtension('$prefix.modules', (_, _) async => _answer(() => modules(databaseOf())));
    developer.registerExtension(
      '$prefix.rows',
      (_, parameters) async => _answer(
        () => rows(
          database: databaseOf(),
          table: parameters['table'] ?? '',
          offset: int.tryParse(parameters['offset'] ?? '') ?? 0,
          limit: int.tryParse(parameters['limit'] ?? '') ?? 50,
        ),
      ),
    );
    developer.registerExtension(
      '$prefix.queries',
      (_, parameters) async => _answer(() {
        if (parameters['enable'] case final enable?) {
          queryLog.isEnabled = enable == 'true';
        }
        if (parameters['clear'] == 'true') {
          queryLog.clear();
        }
        return queries();
      }),
    );
  }

  developer.ServiceExtensionResponse _answer(Map<String, Object?> Function() read) {
    try {
      return developer.ServiceExtensionResponse.result(jsonEncode(read()));
    } on Object catch (error) {
      return developer.ServiceExtensionResponse.error(developer.ServiceExtensionResponse.extensionError, '$error');
    }
  }

  /// The modules of [database], each with its version and its tables.
  Map<String, Object?> modules(CommonDatabase? database) {
    if (database == null) return {'open': false, 'modules': const <Object>[]};
    final tables = database
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT "
          "LIKE 'sqlite_%' ORDER BY name",
        )
        .map((row) => row['name'] as String)
        .toList();
    return {
      'open': true,
      'modules': database
          .select('SELECT name, version FROM ${ModuleVersions.table} ORDER BY name')
          .map(
            (row) => {
              'name': row['name'],
              'version': row['version'],
              'tables': [
                for (final table in tables)
                  if (table.startsWith('${row['name']}_'))
                    {'name': table, 'rows': _count(database: database, table: table)},
              ],
            },
          )
          .toList(),
    };
  }

  int _count({required CommonDatabase database, required String table}) =>
      database.select('SELECT count(*) AS n FROM ${sqlIdentifier.quote(table)}').single['n']! as int;

  /// Up to [limit] rows of [table] from [offset], as JSON; bytes show as
  /// their length and first bytes.
  Map<String, Object?> rows({
    required CommonDatabase? database,
    required String table,
    required int offset,
    required int limit,
  }) {
    if (database == null) return {'open': false};
    final exists = database.select(
      "SELECT 1 FROM sqlite_master WHERE type IN ('table', 'view') AND "
      'name = ?',
      [table],
    );
    if (exists.isEmpty || !sqlIdentifier.isValid(table)) {
      throw ArgumentError.value(table, 'table', 'is no table');
    }
    final result = database.select('SELECT * FROM ${sqlIdentifier.quote(table)} LIMIT ? OFFSET ?', [
      limit.clamp(1, maxPage),
      if (offset < 0) 0 else offset,
    ]);
    return {
      'open': true,
      'table': table,
      'total': _count(database: database, table: table),
      'offset': offset,
      'columns': result.columnNames,
      'rows': result.rows.map((row) => row.map(_json).toList()).toList(),
    };
  }

  Object? _json(Object? value) => switch (value) {
    final Uint8List bytes =>
      '<${bytes.length} bytes: ${bytes.take(16).map((byte) => byte.toRadixString(16).padLeft(2, '0')).toList().join()}>',
    final double number when !number.isFinite => '$number',
    _ => value,
  };

  /// The statements the typed tables ran last, the newest first.
  Map<String, Object?> queries() => {
    'enabled': queryLog.isEnabled,
    'queries': queryLog.entries.reversed.map((entry) => entry.toJson()).toList(),
  };
}
