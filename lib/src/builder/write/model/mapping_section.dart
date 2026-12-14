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

import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The functions that read a model from a row and write it as values:
/// read, stored, write, lists, key and encoded key.
final class MappingSection extends ModelSection {
  /// The section written with [tables].
  MappingSection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.className;
    final own = tables.columns.of(model);
    final keyIndex = own.indexWhere((column) => column.schema.isPrimary);
    final tree = _ReadContext(model: model, isStored: false, keyIndex: keyIndex, relationOffset: own.length);
    code
      ..writeln()
      ..writeln(
        '$name _read$name(db.RowValues row, int at, db.Loaded loaded) => '
        '$name(',
      );
    for (final argument in _arguments(fields: model.fields, context: tree)) {
      code.writeln('  $argument,');
    }
    code.writeln(');');
    final sources = [name, if (model.isDraftUsed) '${name}Draft'];
    for (final source in sources) {
      final stored = _ReadContext(model: model, isStored: true, keyIndex: keyIndex, relationOffset: 0);
      code
        ..writeln()
        ..writeln('$name _stored$source(db.RowValues row, $source source) => $name(');
      for (final argument in _arguments(fields: model.fields, context: stored)) {
        code.writeln('  $argument,');
      }
      code
        ..writeln(');')
        ..writeln()
        ..writeln('List<Object?> _write$source($source value) => [');
      final isDraft = source != name;
      if (isDraft) {
        for (final field in model.draftFields) {
          if (field is ValueField && field.isDefaultNow) {
            code.writeln('  ${field.type.nullable.writeCode('value.${field.name}')},');
            continue;
          }
          for (final column in tables.columns.ofFields(fields: [field], prefix: '', receiver: 'value')) {
            code.writeln('  ${column.write},');
          }
        }
      } else {
        for (final column in own) {
          code.writeln('  ${column.write},');
        }
      }
      code.writeln('];');
      if (model.lists.isNotEmpty) {
        code
          ..writeln()
          ..writeln('List<List<Object>> _listsOf$source($source value) => [');
        for (final list in model.lists) {
          final key = tables.model(list.target).key;
          code.writeln(
            '  [for (final item in value.${list.name}) '
            '${key.type.writeCode('item.${key.name}')}],',
          );
        }
        code.writeln('];');
      }
    }
    code
      ..writeln()
      ..writeln(
        '${model.keyTypeCode} _keyOf$name($name value) => '
        '${_keyOfCode(model)};',
      )
      ..writeln()
      ..writeln(
        'List<Object> _encode${name}Key(${model.keyTypeCode} value) => '
        '[${_encodeKeyCode(model).join(', ')}];',
      );
  }

  String _keyOfCode(ModelSpec model) {
    if (!model.isKeyComposite) return 'value.${model.key.name}';
    final parts = [
      for (final field in model.keyFields) '${field.name}: ${_keyPartOf(field: field, access: 'value.${field.name}')}',
    ];
    return '${model.keyClassName}(${parts.join(', ')})';
  }

  /// The key held by [field], read from [access].
  String _keyPartOf({required FieldSpec field, required String access}) => switch (field) {
    ValueField() => access,
    RelationField(:final target) => '$access.${tables.model(target).key.name}',
    RefField(:final target) => '$access.key as ${tables.model(target).key.type.code}',
    ListField() || EmbeddedField() => access,
  };

  List<String> _encodeKeyCode(ModelSpec model) {
    if (!model.isKeyComposite) return [model.key.type.writeCode('value')];
    return [for (final field in model.keyFields) tables.keyTypeOf(field).writeCode('value.${field.name}')];
  }

  /// The arguments of the constructor of the class whose fields are
  /// [fields], read as [context] says.
  ///
  /// A converted field of the model a write stored is taken from the value
  /// written, [isTopLevel] for a field of the model itself: a converter
  /// gives back the value it was given, and decoding it again, such as a
  /// JSON object, would cost more than the write.
  List<String> _arguments({required List<FieldSpec> fields, required _ReadContext context, bool isTopLevel = true}) => [
    for (final field in fields) '${field.name}: ${_read(field: field, context: context, isTopLevel: isTopLevel)}',
  ];

  String _read({required FieldSpec field, required _ReadContext context, required bool isTopLevel}) {
    switch (field) {
      case ValueField(:final type):
        final index = context.index(context.nextColumn());
        if (context.isStored && isTopLevel && type.converter != null) {
          return 'source.${field.name}';
        }
        return type.readCode(index);
      case RefField(:final target, :final isNullable):
        final index = context.index(context.nextColumn());
        final key = tables.model(target).key.type;
        final read = 'db.Ref<$target>(${key.readCode(index)})';
        return isNullable ? 'row.isNull($index) ? null : $read' : read;
      case RelationField():
        final key = context.nextColumn();
        if (context.isStored) return 'source.${field.name}';
        final target = tables.model(field.target);
        final offset = context.relationOffset;
        context.relationOffset += tables.width(target);
        final read = '${target.shapeName}.read(row, ${context.index(offset)}, loaded)';
        return field.isNullable ? 'row.isNull(${context.index(key)}) ? null : $read' : read;
      case ListField():
        if (context.isStored) return 'source.${field.name}';
        return '${context.model.listShapeName(field)}.of(loaded: loaded, '
            'owner: row.encoded(${context.index(context.keyIndex)}))';
      case EmbeddedField():
        return '${field.className}(${_arguments(fields: field.fields, context: context, isTopLevel: false).join(', ')})';
    }
  }
}

/// Where the generated mapping of a model reads each field: the next
/// column, the next related row, and whether it builds a model a write
/// stored, from the value it wrote.
final class _ReadContext {
  final ModelSpec model;
  final bool isStored;
  final int keyIndex;
  int relationOffset;
  int _column = 0;

  _ReadContext({required this.model, required this.isStored, required this.keyIndex, required this.relationOffset});

  int nextColumn() => _column++;

  /// The index [offset] as the mapping writes it: from `at` in a read,
  /// from 0 in a write.
  String index(int offset) => isStored
      ? '$offset'
      : offset == 0
      ? 'at'
      : 'at + $offset';
}
