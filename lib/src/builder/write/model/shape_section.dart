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

import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/model/stamp.dart';
import 'package:fiber_database/src/builder/spec/relation/relation_index.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The shape of the table of a model: its columns, its key, its options,
/// its relations and lists, and the functions that read and write it.
final class ShapeSection extends ModelSection {
  /// The section written with [tables].
  ShapeSection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.className;
    final own = tables.columns.of(model);
    final table = tables.columns.tableOf(model);
    String quoted(Iterable<String> names) => '[${names.map((name) => "'$name'").join(', ')}]';
    code
      ..writeln()
      ..writeln('/// The shape of the table of [$name].')
      ..writeln(
        'const db.TableShape<${tables.generics(model)}> ${model.shapeName} = '
        'db.TableShape(',
      )
      ..writeln("  name: '${model.tableIn(package.module)}',")
      ..writeln('  columns: ${quoted(own.map((column) => column.schema.name).toList())},')
      ..writeln("  key: '${table.keyColumns.first.name}',")
      ..writeln('  keyGeneration: db.KeyGeneration.${model.keyGeneration.name},')
      ..writeln('  draftColumns: ${quoted(_draftColumns(model))},');
    if (model.isKeyComposite) {
      code.writeln('  keyColumns: ${quoted(table.keyColumns.map((column) => column.name).toList())},');
    }
    for (final stamp in Stamp.values) {
      if (model.stampField(stamp) case final field?) {
        code.writeln("  ${stamp.name}: '${field.column}',");
      }
    }
    if (model.versionField case final field?) {
      code.writeln("  version: '${field.column}',");
    }
    final now = [
      for (final column in _valueColumns(model))
        if (column.field.isDefaultNow) column.column,
    ];
    if (now.isNotEmpty) {
      code.writeln('  defaultNow: ${quoted(now)},');
    }
    final rules = [
      for (final column in _valueColumns(model))
        for (final rule in column.field.rules) _columnRule(column: column, rule: rule),
    ];
    if (rules.isNotEmpty) {
      code.writeln('  rules: [${rules.join(', ')}],');
    }
    final unique = [
      for (final column in table.columns)
        if (column.isUnique) [column.name],
      for (final group in table.indexGroups)
        if (group.isUnique) group.columns,
      if (model.isKeyComposite) table.keyColumns.map((column) => column.name).toList(),
    ];
    if (unique.isNotEmpty) {
      code.writeln('  uniqueGroups: [${unique.map(quoted).join(', ')}],');
    }
    final fields = [for (final MapEntry(key: column, value: path) in _fieldPaths(model).entries) "'$column': '$path'"];
    if (fields.isNotEmpty) {
      code.writeln('  fields: {${fields.join(', ')}},');
    }
    if (table.searchColumns.isNotEmpty) {
      code.writeln("  search: '${table.searchTable}',");
    }
    if (model.isSoftDelete) {
      code.writeln('  isSoftDelete: true,');
    }
    if (model.isWithoutRowId) {
      code.writeln('  isWithoutRowId: true,');
    }
    if (model.expiresAfter case final expiry?) {
      code.writeln(
        "  expiry: db.Expiry(column: '${model.stampField(Stamp.createdAt)!.column}', "
        'lifetime: Duration(microseconds: ${expiry.inMicroseconds})),',
      );
    }
    if (model.relations.isNotEmpty) {
      code.writeln('  relations: [');
      for (final relation in model.relations) {
        code.writeln(
          "    db.RelationShape(segment: '${snakeCase(relation.name)}', "
          "column: '${relation.column}', "
          'target: ${tables.model(relation.target).shapeName}, '
          'isNullable: ${relation.isNullable}),',
        );
      }
      code.writeln('  ],');
    }
    if (model.lists.isNotEmpty) {
      code.writeln('  lists: [${model.lists.map(model.listShapeName).join(', ')}],');
    }
    final ownLists = model.lists.map((list) => model.listTableIn(module: package.module, field: list)).toSet();
    final cascades = [
      for (final name in tables.columns.cascadesOf(table.name))
        if (!ownLists.contains(name)) name,
    ];
    if (cascades.isNotEmpty) {
      code.writeln('  cascades: ${quoted(cascades)},');
    }
    final draft = model.isDraftUsed ? '${name}Draft' : name;
    code
      ..writeln('  read: _read$name,')
      ..writeln('  write: _write$name,')
      ..writeln('  writeDraft: _write$draft,')
      ..writeln('  stored: _stored$name,')
      ..writeln('  storedDraft: _stored$draft,');
    if (model.lists.isNotEmpty) {
      code
        ..writeln('  writeLists: _listsOf$name,')
        ..writeln('  writeDraftLists: _listsOf$draft,');
    }
    code
      ..writeln('  keyOf: _keyOf$name,')
      ..writeln('  encodeKey: _encode${name}Key,')
      ..writeln('  where: ${model.whereName}.new,')
      ..writeln('  updates: ${model.updatesName}.new,')
      ..writeln(');');
    for (final list in model.lists) {
      final target = tables.model(list.target);
      code
        ..writeln()
        ..writeln('/// The list [$name.${list.name}].')
        ..writeln(
          'const db.ListShape<${target.className}> ${model.listShapeName(list)} '
          '= db.ListShape(',
        )
        ..writeln("  segment: '${snakeCase(list.name)}',")
        ..writeln("  table: '${model.listTableIn(module: package.module, field: list)}',")
        ..writeln("  ownerKey: '${model.key.column}',")
        ..writeln("  owner: '${model.linkColumn}',")
        ..writeln("  item: '${target.linkColumn}',")
        ..writeln('  target: ${target.shapeName},')
        ..writeln(');');
    }
    for (final reverse in reversesOf(package: package, target: model)) {
      code
        ..writeln()
        ..writeln(
          '/// The rows of [${reverse.source.className}] whose '
          '[${reverse.source.className}.${reverse.field.name}] is a '
          '[$name].',
        )
        ..writeln(
          'const db.ReverseShape<${reverse.source.className}> '
          '${reverse.shapeNameOf(model)} = db.ReverseShape(',
        )
        ..writeln('  source: ${reverse.source.shapeName},')
        ..writeln("  column: '${reverse.field.column}',")
        ..writeln("  ownerKey: '${model.key.column}',")
        ..writeln(');');
    }
  }

  /// The columns a draft of [model] writes, in order.
  List<String> _draftColumns(ModelSpec model) => tables.columns
      .ofFields(fields: model.draftFields, prefix: '', receiver: 'value')
      .map((column) => column.schema.name)
      .toList();

  static String _columnRule({required _ValueColumn column, required String rule}) =>
      "db.ColumnRule(column: '${column.column}', "
      "field: '${column.path}', rule: $rule)";

  /// The path of the field of each column of [model], as written in the
  /// model, such as `address.street` for an embedded field.
  static Map<String, String> _fieldPaths(ModelSpec model) {
    final paths = <String, String>{};
    void walk({required List<FieldSpec> fields, required String prefix, required String path}) {
      for (final field in fields) {
        switch (field) {
          case ValueField(:final column) || KeyHolderField(:final column):
            paths['$prefix$column'] = '$path${field.name}';
          case EmbeddedField():
            walk(fields: field.fields, prefix: '$prefix${field.column}_', path: '$path${field.name}.');
          case ListField():
            break;
        }
      }
    }

    walk(fields: model.fields, prefix: '', path: '');
    return paths;
  }

  /// The value fields of [model], embedded ones included, with their
  /// columns and their paths.
  static List<_ValueColumn> _valueColumns(ModelSpec model) {
    final found = <_ValueColumn>[];
    void walk({required List<FieldSpec> fields, required String prefix, required String path}) {
      for (final field in fields) {
        switch (field) {
          case ValueField():
            found.add(_ValueColumn(field: field, column: '$prefix${field.column}', path: '$path${field.name}'));
          case EmbeddedField():
            walk(fields: field.fields, prefix: '$prefix${field.column}_', path: '$path${field.name}.');
          case KeyHolderField():
          case ListField():
            break;
        }
      }
    }

    walk(fields: model.fields, prefix: '', path: '');
    return found;
  }
}

/// A value field of a model, embedded or not, with its column and its
/// path from the model.
final class _ValueColumn {
  final ValueField field;
  final String column;
  final String path;

  const _ValueColumn({required this.field, required this.column, required this.path});
}
