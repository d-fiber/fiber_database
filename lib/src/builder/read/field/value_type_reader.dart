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

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:fiber_database/src/builder/code/dart_string.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';

/// Reads the types of the fields kept in one column, and their defaults:
/// `int`, `double`, `bool`, `String`, `DateTime`, `Duration`, `Uint8List`,
/// an enum, or an extension type over one of them.
final class ValueTypeReader {
  /// The value types, as the refusals list them.
  static const String allowedTypes =
      'int, double, bool, String, DateTime, Duration, Uint8List, an enum, or '
      'an extension type over one of them, nullable or not';

  /// A reader of value types.
  const ValueTypeReader();

  /// Whether [type] is kept in one column, its extension type unwrapped.
  bool isValue(DartType type) => switch (type.element) {
    final ExtensionTypeElement element => kindOf(element.representation.type) != null,
    _ => kindOf(type) != null,
  };

  /// The type [type] of a field kept in one column, or [notStorable] given
  /// to [refuse] when no column holds it.
  FieldType read({required DartType type, required String notStorable, required FieldRefusal refuse}) {
    Never stop() => refuse(notStorable);
    final isNullable = type.nullabilitySuffix == NullabilitySuffix.question;
    final element = type.element;
    if (element is ExtensionTypeElement) {
      final representation = element.representation;
      final wrapped = representation.type;
      final kind = kindOf(wrapped);
      if (kind == null || wrapped.nullabilitySuffix == NullabilitySuffix.question) {
        stop();
      }
      final typeName = element.name ?? '';
      if (typeName.startsWith('_') || !representation.isPublic) {
        refuse(
          'is a $typeName, which the generated file cannot name or read: '
          'make it public with a public representation '
          '(extension type $typeName(${wrapped.getDisplayString()} value))',
        );
      }
      final library = element.library;
      if (!library.typeSystem.isSubtypeOf(element.thisType, library.typeProvider.objectType)) {
        refuse(
          'is a $typeName, an extension type that does not implement Object, '
          'so the generated code cannot use it as a value that is never '
          'null: add implements Object (extension type const '
          '$typeName(${wrapped.getDisplayString()} '
          '${representation.name}) implements Object {})',
        );
      }
      final constructor = element.primaryConstructor;
      return FieldType(
        code: typeName,
        kind: kind,
        isNullable: isNullable,
        enumCode: kind == ValueKind.enumeration ? wrapped.element?.name : null,
        representation: representation.name,
        isConstructible: constructor.name == 'new' && constructor.isPublic,
        libraries: [
          '${element.library.uri}',
          if (kind == ValueKind.enumeration || kind == ValueKind.blob) '${wrapped.element?.library?.uri}',
        ],
      );
    }
    final kind = kindOf(type);
    if (kind == null) {
      stop();
    }
    final typeName = element?.name ?? type.getDisplayString();
    if (kind == ValueKind.enumeration && typeName.startsWith('_')) {
      refuse('is the private enum $typeName, which the generated file cannot name');
    }
    return FieldType(
      code: typeName,
      kind: kind,
      isNullable: isNullable,
      enumCode: kind == ValueKind.enumeration ? typeName : null,
      libraries: [if (kind == ValueKind.enumeration || kind == ValueKind.blob) '${element?.library?.uri}'],
    );
  }

  /// What the value of [type] is, or `null` when one column cannot hold
  /// it.
  ValueKind? kindOf(DartType type) => switch (type) {
    _ when type.isDartCoreInt => ValueKind.integer,
    _ when type.isDartCoreDouble => ValueKind.real,
    _ when type.isDartCoreBool => ValueKind.boolean,
    _ when type.isDartCoreString => ValueKind.text,
    InterfaceType(element: EnumElement()) => ValueKind.enumeration,
    InterfaceType(:final element) when element.library.isDartCore => switch (element.name) {
      'DateTime' => ValueKind.dateTime,
      'Duration' => ValueKind.duration,
      _ => null,
    },
    InterfaceType(:final element) when element.name == 'Uint8List' && '${element.library.uri}' == 'dart:typed_data' =>
      ValueKind.blob,
    _ => null,
  };

  /// [value], the default of a constructor parameter of [type], as Dart.
  String defaultCode({required DartObject value, required FieldType type, required FieldRefusal refuse}) {
    if (value.isNull) return 'null';
    final literal = _literalOf(value: value, type: type);
    if (literal != null && literal.sql.contains('\u0000')) {
      refuse(
        'has a default text that holds a NUL character, which SQLite reads '
        'as the end of the statement that creates the column: remove it, '
        'or give the value when the row is written',
      );
    }
    if (literal == null) {
      refuse(
        'has a default value the generated draft cannot copy: use a literal, '
        'an enum value or a const Duration',
      );
    }
    final dart = literal.dart;
    return switch (type) {
      FieldType(representation: null) => dart,
      FieldType(isConstructible: true) => 'const ${type.code}($dart)',
      FieldType() => '$dart as ${type.code}',
    };
  }

  /// [value] as SQL, or `null` when it is null.
  String? defaultSql({required DartObject value, required FieldType type}) =>
      value.isNull ? null : _literalOf(value: value, type: type)?.sql;

  _Literal? _literalOf({required DartObject value, required FieldType type}) {
    final unwrapped = type.representation == null ? value : (value.getField(type.representation!) ?? value);
    switch (type.kind) {
      case ValueKind.integer:
        final number = unwrapped.toIntValue();
        return number == null ? null : _Literal(dart: '$number', sql: '$number');
      case ValueKind.real:
        final number = unwrapped.toDoubleValue();
        return number == null || !number.isFinite ? null : _Literal(dart: '$number', sql: '$number');
      case ValueKind.boolean:
        final isOn = unwrapped.toBoolValue();
        return isOn == null ? null : _Literal(dart: '$isOn', sql: isOn ? '1' : '0');
      case ValueKind.text:
        final text = unwrapped.toStringValue();
        return text == null ? null : _Literal(dart: dartString(text), sql: "'${text.replaceAll("'", "''")}'");
      case ValueKind.enumeration:
        final name = unwrapped.variable?.name;
        return name == null ? null : _Literal(dart: '${type.enumCode}.$name', sql: "'$name'");
      case ValueKind.enumIndex:
        final name = unwrapped.variable?.name;
        final index = unwrapped.getField('index')?.toIntValue();
        return name == null || index == null ? null : _Literal(dart: '${type.enumCode}.$name', sql: '$index');
      case ValueKind.duration:
        final micros = (unwrapped.getField('inMicroseconds') ?? unwrapped.getField('_duration'))?.toIntValue();
        return micros == null ? null : _Literal(dart: 'const Duration(microseconds: $micros)', sql: '$micros');
      case ValueKind.dateTime:
      case ValueKind.blob:
        return null;
    }
  }
}

/// A constant written as Dart and as SQL.
final class _Literal {
  final String dart;
  final String sql;

  const _Literal({required this.dart, required this.sql});
}
