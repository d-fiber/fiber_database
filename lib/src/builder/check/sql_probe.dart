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

import 'dart:typed_data';

import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/builder/spec/query/queries_spec.dart';
import 'package:fiber_database/src/builder/spec/query/query_method_spec.dart';
import 'package:fiber_database/src/builder/spec/view_spec.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/version/schema_version.dart';
import 'package:source_gen/source_gen.dart';
import 'package:sqlite3/sqlite3.dart';

/// Checks the views and the `@SqlQuery` statements of [package] against
/// [version], its last version, on a database in memory created from that
/// version: each one compiles in SQLite, and gives a column for each field
/// of its rows.
///
/// A statement runs with a value of the declared type of each of its
/// parameters, never null, so that `LIMIT :count` or `:days * 86400` runs
/// as it will on a phone: SQLite refuses a null where it needs a number.
///
/// Throws an [InvalidGenerationSourceError] with the message of SQLite, or
/// the column that is missing.
void probeStatements({required PackageSpec package, required SchemaVersion version}) {
  if (package.views.isEmpty && package.queries.isEmpty) return;
  final database = sqlite3.openInMemory();
  try {
    for (final table in version.tables) {
      table.createStatements.forEach(database.execute);
    }
    for (final view in package.views) {
      _probeView(database: database, module: package.module, view: view);
    }
    for (final queries in package.queries) {
      for (final method in queries.methods) {
        _probeQuery(database: database, queries: queries, method: method);
      }
    }
  } finally {
    database.close();
  }
}

void _probeView({required Database database, required String module, required ViewSpec view}) {
  final name = view.viewIn(module);
  final List<String> columns;
  try {
    final create = 'CREATE VIEW ${sqlIdentifier.quote(name)} AS ${view.query}';
    final statements = database.prepareMultiple(create);
    try {
      if (statements.length != 1) {
        throw InvalidGenerationSourceError(
          'The query of the view ${view.className} holds more than one '
          'statement: the migration that creates the view would run each '
          'of them. Keep one SELECT.',
        );
      }
      statements.single.execute();
    } finally {
      for (final statement in statements) {
        statement.close();
      }
    }
    columns = database.select('SELECT * FROM ${sqlIdentifier.quote(name)} LIMIT 0').columnNames;
  } on SqliteException catch (error) {
    throw InvalidGenerationSourceError(
      'The query of the view ${view.className} does not compile on the '
      'tables of the package: ${error.message}. Name the tables by their '
      'full names, such as ${module}_notes.',
    );
  }
  for (final field in view.fields) {
    if (!columns.contains(field.column)) {
      throw InvalidGenerationSourceError(
        'The query of the view ${view.className} gives no column '
        '${field.column} for its field "${field.name}" (it gives '
        '${columns.join(', ')}): name the column with AS ${field.column}, '
        'or the field with @ColumnName.',
      );
    }
  }
}

void _probeQuery({required Database database, required QueriesSpec queries, required QueryMethodSpec method}) {
  final where = '${queries.className}.${method.name}';
  final List<String> columns;
  try {
    final statements = database.prepareMultiple(method.sql);
    try {
      if (statements.length != 1) {
        throw InvalidGenerationSourceError(
          'The @SqlQuery of $where holds more than one statement: a '
          '@SqlQuery runs one SELECT.',
        );
      }
      if (!statements.single.isReadOnly) {
        throw InvalidGenerationSourceError(
          'The @SqlQuery of $where writes to the database: a @SqlQuery '
          'reads rows, a write goes through the typed tables.',
        );
      }
      columns = statements.single.select(_probeValues(method)).columnNames;
    } finally {
      for (final statement in statements) {
        statement.close();
      }
    }
  } on SqliteException catch (error) {
    throw InvalidGenerationSourceError(
      'The @SqlQuery of $where does not compile on the tables of the '
      'package: ${error.message}.',
    );
  }
  if (method.rowType != null) {
    if (columns.length != 1) {
      throw InvalidGenerationSourceError(
        'The @SqlQuery of $where answers rows of one value, but its '
        'statement gives ${columns.length} columns (${columns.join(', ')}): '
        'select one column, or answer a class of its columns.',
      );
    }
    return;
  }
  for (final field in method.rowFields) {
    if (!columns.contains(field.column)) {
      throw InvalidGenerationSourceError(
        'The @SqlQuery of $where gives no column ${field.column} for the '
        'field "${field.name}" of ${method.rowClass} (it gives '
        '${columns.join(', ')}): name the column with AS ${field.column}, or '
        'the field with @ColumnName.',
      );
    }
  }
}

/// A value of the declared type of each parameter [method] binds, in the
/// order of its `?`.
List<Object> _probeValues(QueryMethodSpec method) => method.order
    .map((name) => _probeValueOf(method.parameters.firstWhere((parameter) => parameter.name == name).type.kind))
    .toList();

/// A value of [kind] as SQLite stores it: 1 for a number, so that a
/// `LIMIT` or a division reads it as a count, and an empty text or bytes.
Object _probeValueOf(ValueKind kind) => switch (kind) {
  ValueKind.integer || ValueKind.boolean || ValueKind.dateTime || ValueKind.duration || ValueKind.enumIndex => 1,
  ValueKind.real => 1.0,
  ValueKind.text || ValueKind.enumeration => '',
  ValueKind.blob => Uint8List(0),
};
