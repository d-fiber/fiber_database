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

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/foreign_key.dart';
import 'package:fiber_database/src/schema/table/index_group.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:fiber_database/src/schema/table/view_schema.dart';
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:fiber_database/src/schema/version/schema_step.dart';
import 'package:fiber_database/src/schema/version/schema_version.dart';
import 'package:source_gen/source_gen.dart';

/// The history held by [library], the history file [file] whose text is
/// [source].
///
/// The analyzer computes the const, so the history is read as the compiler
/// would read it, never parsed as text.
///
/// Throws an [InvalidGenerationSourceError] when the file is not a history
/// the builder wrote: a syntax error, such as a file cut short, which the
/// analyzer would otherwise read as a shorter history, a declaration that
/// is no constant history, or several histories.
ModuleHistory readHistory({required LibraryElement library, required String source, required String file}) {
  Never refuse(String reason) => throw InvalidGenerationSourceError(
    '$file is not a history the builder wrote ($reason): restore it from '
    'the history of the code.',
  );
  final syntax = parseString(content: source, throwIfDiagnostics: false);
  if (syntax.errors.isNotEmpty) {
    refuse(syntax.errors.first.message);
  }
  final histories = <ModuleHistory>[];
  for (final element in library.topLevelVariables) {
    final value = element.computeConstantValue();
    if (value == null || value.type?.element?.name != 'ModuleHistory') {
      refuse('${element.name} is not a constant history');
    }
    try {
      histories.add(_history(value));
    } on FormatException catch (error) {
      refuse(error.message);
    }
  }
  if (histories.length != 1) {
    refuse('it holds ${histories.length} histories rather than one');
  }
  return histories.single;
}

ModuleHistory _history(DartObject value) => ModuleHistory(
  module: _string(value: value, name: 'module'),
  versions: [for (final version in _list(value: value, name: 'versions')) _version(version)],
);

SchemaVersion _version(DartObject value) => SchemaVersion(
  version: _int(value: value, name: 'version'),
  step: _step(_field(value: value, name: 'step')),
  tables: [for (final table in _list(value: value, name: 'tables')) _table(table)],
  views: [
    for (final view in _list(value: value, name: 'views'))
      ViewSchema(
        name: _string(value: view, name: 'name'),
        query: _string(value: view, name: 'query'),
      ),
  ],
  seeds: [for (final seed in _list(value: value, name: 'seeds')) _text(seed)],
);

SchemaStep _step(DartObject value) => switch (value.type?.element?.name) {
  'SqlSchemaStep' => SqlSchemaStep([for (final statement in _list(value: value, name: 'statements')) _text(statement)]),
  'CodeSchemaStep' => CodeSchemaStep(_string(value: value, name: 'method')),
  final other => throw FormatException('$other is not a step.'),
};

TableSchema _table(DartObject value) => TableSchema(
  name: _string(value: value, name: 'name'),
  columns: [for (final column in _list(value: value, name: 'columns')) _column(column)],
  indexGroups: [
    for (final group in _list(value: value, name: 'indexGroups'))
      IndexGroup(
        columns: [for (final column in _list(value: group, name: 'columns')) _text(column)],
        isUnique: _bool(value: group, name: 'isUnique'),
      ),
  ],
  searchColumns: [for (final column in _list(value: value, name: 'searchColumns')) _text(column)],
  isWithoutRowId: _bool(value: value, name: 'isWithoutRowId'),
  isUniqueAmongLive: _bool(value: value, name: 'isUniqueAmongLive'),
);

ColumnSchema _column(DartObject value) {
  final defaultSql = _field(value: value, name: 'defaultSql');
  final references = _field(value: value, name: 'references');
  return ColumnSchema(
    name: _string(value: value, name: 'name'),
    kind: ValueKind.values.byName(_enum(value: value, name: 'kind')),
    isRequired: _bool(value: value, name: 'isRequired'),
    isPrimary: _bool(value: value, name: 'isPrimary'),
    isAutoIncrement: _bool(value: value, name: 'isAutoIncrement'),
    isUnique: _bool(value: value, name: 'isUnique'),
    isIndexed: _bool(value: value, name: 'isIndexed'),
    defaultSql: defaultSql.isNull ? null : defaultSql.toStringValue(),
    references: references.isNull
        ? null
        : ForeignKey(
            table: _string(value: references, name: 'table'),
            column: _string(value: references, name: 'column'),
            onDelete: OnChange.values.byName(_enum(value: references, name: 'onDelete')),
          ),
  );
}

DartObject _field({required DartObject value, required String name}) =>
    value.getField(name) ?? (throw FormatException('The history has no field $name.'));

String _text(DartObject value) => value.toStringValue() ?? (throw const FormatException('A value is not a text.'));

String _string({required DartObject value, required String name}) =>
    _field(value: value, name: name).toStringValue() ?? (throw FormatException('$name is not a text.'));

int _int({required DartObject value, required String name}) =>
    _field(value: value, name: name).toIntValue() ?? (throw FormatException('$name is not an int.'));

bool _bool({required DartObject value, required String name}) =>
    _field(value: value, name: name).toBoolValue() ?? (throw FormatException('$name is not a bool.'));

String _enum({required DartObject value, required String name}) =>
    _field(value: value, name: name).variable?.name ?? (throw FormatException('$name is not an enum value.'));

List<DartObject> _list({required DartObject value, required String name}) =>
    _field(value: value, name: name).toListValue() ?? (throw FormatException('$name is not a list.'));
