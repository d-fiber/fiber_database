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
import 'package:fiber_database/src/builder/check/model/column_check.dart';
import 'package:fiber_database/src/builder/check/model/key_check.dart';
import 'package:fiber_database/src/builder/check/model/model_check.dart';
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/field_reader.dart' show FieldReader;
import 'package:fiber_database/src/builder/read/on_change_reader.dart';
import 'package:fiber_database/src/builder/read/row_class.dart';
import 'package:fiber_database/src/builder/spec/model/group_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:source_gen/source_gen.dart';

/// Reads a `@Table` class into a [ModelSpec], or stops the build with an
/// [InvalidGenerationSourceError] that names the class, the field and what
/// to change.
///
/// It reads the options of the annotation and finds the key; a
/// [FieldReader] reads each field, and the checks of the models refuse
/// what the tables could not follow.
final class TableReader {
  /// Finds `@Table()`, by name so that the builder does not load the
  /// package it reads.
  static final TypeChecker table = checkers.table;

  /// A reader of models.
  const TableReader();

  /// The model of [element], annotated with `@Table`.
  ///
  /// Throws an [InvalidGenerationSourceError] when the class cannot be a
  /// table: not a public final class, a field that is not final, not a
  /// named parameter of its constructor or of a type the tables cannot
  /// keep, no key or several, or a name that is not a SQL name.
  ModelSpec read(ClassElement element) {
    final className = element.name ?? '';
    checkRowClass(element: element, className: className, what: '@Table');
    final annotation = ConstantReader(table.firstAnnotationOf(element));
    final name = annotation.peek('name')?.stringValue ?? pluralOf(snakeCase(className));
    if (!sqlIdentifier.isValid(name)) {
      throw InvalidGenerationSourceError(
        "@Table(name: '$name') on $className must be lowercase letters, "
        'digits and underscores: it names the table and its getter.',
        element: element,
      );
    }
    final primaryKey = _names(annotation: annotation, field: 'primaryKey');
    final keyNames = primaryKey.isEmpty
        ? {_keyNameOf(element: element, className: className)}
        : _compositeKeyOf(element: element, className: className, names: primaryKey);
    final fields = const FieldReader().fieldsOf(
      element: element,
      className: className,
      keyNames: keyNames,
      isComposite: primaryKey.isNotEmpty,
      embedding: const [],
    );
    checkColumns(element: element, className: className, fields: fields);
    if (primaryKey.isEmpty) {
      checkKey(element: element, className: className, fields: fields, keyName: keyNames.single);
    } else {
      checkCompositeKey(element: element, className: className, fields: fields, names: primaryKey);
    }
    final renamedFrom = annotation.peek('renamedFrom')?.stringValue;
    if (renamedFrom != null && !sqlIdentifier.isValid(renamedFrom)) {
      throw InvalidGenerationSourceError(
        "@Table(renamedFrom: '$renamedFrom') on $className must be lowercase "
        'letters, digits and underscores: it is the old name the table '
        'took after the module.',
        element: element,
      );
    }
    final model = ModelSpec(
      className: className,
      libraryUri: '${element.library.uri}',
      tableName: name,
      onDelete: onChangeOf(annotation.read('onDelete')),
      fields: fields,
      primaryKey: primaryKey,
      groups: [
        for (final group in _groupsOf(annotation: annotation, field: 'indexes'))
          GroupSpec(fields: group, isUnique: false),
        for (final group in _groupsOf(annotation: annotation, field: 'unique'))
          GroupSpec(fields: group, isUnique: true),
      ],
      isSoftDelete: annotation.read('isSoftDelete').boolValue,
      expiresAfter: _durationOf(annotation.read('expiresAfter')),
      renamedFrom: renamedFrom == name ? null : renamedFrom,
      isWithoutRowId: annotation.read('isWithoutRowId').boolValue,
    );
    checkModel(element: element, model: model);
    return model;
  }

  /// Whether [field] is a field declared in the class, not static, rather
  /// than the field the analyzer makes up for a getter, which holds no
  /// column.
  static bool _isDeclared(FieldElement field) => !field.isStatic && field.isOriginDeclaration;

  static List<String> _names({required ConstantReader annotation, required String field}) =>
      annotation.read(field).listValue.map((value) => value.toStringValue() ?? '').toList();

  static List<List<String>> _groupsOf({required ConstantReader annotation, required String field}) => annotation
      .read(field)
      .listValue
      .map(
        (group) => (group.getField('fields')?.toListValue() ?? const <DartObject>[])
            .map((name) => name.toStringValue() ?? '')
            .toList(),
      )
      .toList();

  static Duration? _durationOf(ConstantReader value) {
    if (value.isNull) return null;
    final micros = (value.objectValue.getField('inMicroseconds') ?? value.objectValue.getField('_duration'))
        ?.toIntValue();
    return micros == null ? null : Duration(microseconds: micros);
  }

  /// The name of the field that is the key of [element]: the one marked
  /// `@PrimaryKey`, else the field `id`.
  static String _keyNameOf({required ClassElement element, required String className}) {
    final marked = [
      for (final field in element.fields)
        if (_isDeclared(field) && checkers.primaryKey.hasAnnotationOf(field)) field.name ?? '',
    ];
    if (marked.length > 1) {
      throw InvalidGenerationSourceError(
        '$className has ${marked.length} @PrimaryKey fields '
        '(${marked.join(', ')}): a table has one key, keep one of them, or '
        "name them all in @Table(primaryKey: ['${marked.join("', '")}']) for "
        'a key of several columns.',
        element: element,
      );
    }
    if (marked.isNotEmpty) return marked.single;
    final isIdDeclared = element.fields.any((field) => _isDeclared(field) && field.name == 'id');
    if (!isIdDeclared) {
      throw InvalidGenerationSourceError(
        '$className has no key: a @Table model holds a field named id, an '
        'int that SQLite gives to each new row (final int id) or a String '
        'that the app gives, or marks another field @PrimaryKey(), so that '
        'each row can be found, updated and deleted.',
        element: element,
      );
    }
    return 'id';
  }

  static Set<String> _compositeKeyOf({
    required ClassElement element,
    required String className,
    required List<String> names,
  }) {
    Never refuse(String reason) => throw InvalidGenerationSourceError(
      "@Table(primaryKey: ['${names.join("', '")}']) on $className $reason.",
      element: element,
    );
    if (names.length < 2) {
      refuse(
        'names one field: a key of one field is the field id, or the field '
        'marked @PrimaryKey()',
      );
    }
    final unique = names.toSet();
    if (unique.length != names.length) {
      refuse('names a field twice');
    }
    for (final name in names) {
      final isExisting = element.fields.any((field) => _isDeclared(field) && field.name == name);
      if (!isExisting) {
        refuse('names "$name", which is no field of $className');
      }
    }
    if (element.fields.any((field) => _isDeclared(field) && checkers.primaryKey.hasAnnotationOf(field))) {
      refuse(
        'and marks a field @PrimaryKey(): a table has one key, keep one of '
        'the two',
      );
    }
    return unique;
  }
}
