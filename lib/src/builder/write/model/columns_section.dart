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
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The typed columns of a model, or of a class embedded in one, on which
/// a query writes its conditions.
final class ColumnsSection extends ModelSection {
  /// The section written with [tables].
  ColumnsSection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.columnsName;
    code
      ..writeln()
      ..writeln(
        '/// The typed columns of [${model.className}], to write the '
        'conditions of a query.',
      )
      ..writeln('base class $name<R extends Object> extends db.Columns<R> {')
      ..writeln('  /// The columns of [scope].')
      ..writeln('  $name(super.scope);');
    _writeFieldColumns(owner: model.className, fields: model.fields, model: model, isOptional: false);
    code.writeln('}');
  }

  /// Writes the typed columns of [model] read through a relation that may
  /// hold no row: each value of them may be null, whatever its field.
  void writeOptional(ModelSpec model) {
    final name = model.nullableColumnsName;
    code
      ..writeln()
      ..writeln(
        '/// The typed columns of an optional [${model.className}], with the '
        'checks of its absence: each of them reads null on a row that holds '
        'none.',
      )
      ..writeln(
        'final class $name<R extends Object> extends db.Columns<R> '
        'with db.NullableRelation<R> {',
      )
      ..writeln('  /// The columns of [scope].')
      ..writeln('  $name(super.scope);');
    _writeFieldColumns(owner: model.className, fields: model.fields, model: model, isOptional: true);
    code.writeln('}');
  }

  /// Writes the typed columns of the embedded class of [field], each one
  /// nullable when [isOptional], for an object of a row that may be missing.
  void writeEmbedded({required EmbeddedField field, bool isOptional = false}) {
    final name = _embeddedColumnsName(field: field, isOptional: isOptional);
    code
      ..writeln()
      ..writeln(
        '/// The typed columns of an embedded [${field.className}], to write '
        'the conditions of a query${isOptional ? ', on a row that may be missing' : ''}.',
      )
      ..writeln('final class $name<R extends Object> extends db.Columns<R> {')
      ..writeln('  /// The columns of [scope].')
      ..writeln('  $name(super.scope);');
    _writeFieldColumns(owner: field.className, fields: field.fields, model: null, isOptional: isOptional);
    code.writeln('}');
  }

  static String _embeddedColumnsName({required EmbeddedField field, required bool isOptional}) =>
      '${isOptional ? 'Nullable' : ''}${field.className}Columns';

  void _writeFieldColumns({
    required String owner,
    required List<FieldSpec> fields,
    required ModelSpec? model,
    required bool isOptional,
  }) {
    for (final field in fields) {
      code
        ..writeln()
        ..writeln('  /// ${_columnDoc(owner: owner, field: field)}');
      switch (field) {
        case ValueField(:final type):
          final read = isOptional ? type.nullable : type;
          code.writeln('  ${tables.valueColumn(name: field.name, column: field.column, type: read)}');
        case RefField(:final target):
          final isNullable = field.isNullable || isOptional;
          final key = tables.model(target).key.type;
          final ref = 'db.Ref<$target>';
          final encode = key.writeCode('(value.key as ${key.code})');
          final read = '$ref(${key.readCode('0')})';
          code.writeln(
            isNullable
                ? '  late final db.NullableField<R, $ref> ${field.name} = '
                      "nullableEqualityField(name: '${field.column}', encode: ($ref? value) "
                      '=> value == null ? null : $encode, decode: (db.RowValues row) '
                      '=> row.isNull(0) ? null : $read);'
                : '  late final db.Field<R, $ref> ${field.name} = '
                      "equalityField(name: '${field.column}', encode: ($ref value) => "
                      '$encode, decode: (db.RowValues row) => $read);',
          );
        case RelationField():
          final target = tables.model(field.target);
          final columnsName = field.isNullable || isOptional ? target.nullableColumnsName : target.columnsName;
          final scope =
              "columnScope.joinedScope(segment: '${snakeCase(field.name)}', column: '${field.column}', "
              "key: '${target.key.column}')";
          code.writeln(
            '  late final $columnsName<R> ${field.name} = '
            '$columnsName($scope);',
          );
        case ListField():
          final target = tables.model(field.target);
          code.writeln(
            '  late final db.ListColumn<R, ${target.whereName}> ${field.name} = '
            'db.ListColumn(scope: columnScope, list: ${model!.listShapeName(field)}, '
            'create: ${target.whereName}.new);',
          );
        case EmbeddedField():
          final columnsName = _embeddedColumnsName(field: field, isOptional: isOptional);
          code.writeln(
            '  late final $columnsName<R> ${field.name} = '
            "$columnsName(columnScope.embeddedScope('${field.column}'));",
          );
      }
    }
  }

  static String _columnDoc({required String owner, required FieldSpec field}) => switch (field) {
    ValueField() => 'The column of [$owner.${field.name}].',
    RefField() => 'The key [$owner.${field.name}] refers to.',
    RelationField() => 'The columns of the row [$owner.${field.name}] relates to.',
    ListField() => 'The items of the list [$owner.${field.name}].',
    EmbeddedField() => 'The columns of the object [$owner.${field.name}].',
  };
}
