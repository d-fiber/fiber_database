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

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/annotated_field.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/read/field/key_holder_field_reader.dart';
import 'package:fiber_database/src/builder/read/field/list_field_reader.dart';
import 'package:fiber_database/src/builder/read/field/unsupported_type.dart';
import 'package:fiber_database/src/builder/read/field/value_field_reader.dart';
import 'package:fiber_database/src/builder/read/field/value_type_reader.dart';
import 'package:fiber_database/src/builder/read/row_class.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:source_gen/source_gen.dart';

/// Reads the fields of a `@Table` class, or of a class embedded in one,
/// each one by its type: a value kept in one column, a `@Table` model kept
/// as the key of the related row, a `Ref` of a `@Table` model kept as its
/// key, a `List` of a `@Table` model kept in a table of its own, or a
/// plain immutable class embedded in several columns. Any other type is
/// refused, unless a `@Convert` keeps it.
final class FieldReader {
  static const ValueTypeReader _values = ValueTypeReader();

  /// How deep objects may be embedded in one another.
  static const int maxDepth = 4;

  /// The names the generated typed columns and updates already use, which
  /// a field cannot take, `db` and `sql` among them: the prefixes of the
  /// imports of the generated library, which a member named so would hide,
  /// and `copyWith`, which a field would hide from the generated extension
  /// of the model.
  static const Set<String> reservedNames = {
    'any',
    'assign',
    'copyWith',
    'db',
    'equalityField',
    'fresh',
    'hashCode',
    'increase',
    'increments',
    'isNotNull',
    'isNull',
    'noSuchMethod',
    'not',
    'nullableEqualityField',
    'nullableOrderedField',
    'nullableStringField',
    'orderedField',
    'ref',
    'runtimeType',
    'scope',
    'sql',
    'stringField',
    'toString',
    'values',
  };

  /// A reader of fields.
  const FieldReader();

  /// The fields of [element], a model or an object embedded in one through
  /// the classes [embedding], the outermost first, the fields [keyNames]
  /// its key.
  ///
  /// Throws an [InvalidGenerationSourceError] when a parameter of the
  /// constructor is no field, or a field cannot be kept.
  List<FieldSpec> fieldsOf({
    required ClassElement element,
    required String className,
    required Set<String> keyNames,
    required bool isComposite,
    required List<String> embedding,
  }) {
    final constructor = rowConstructorOf(element: element, className: className);
    final parameters = {for (final parameter in constructor.formalParameters) parameter.name ?? '': parameter};
    final fields = [
      for (final field in element.fields)
        if (!field.isStatic && field.isOriginDeclaration)
          _fieldOf(
            field: field,
            className: className,
            parameters: parameters,
            isKey: keyNames.contains(field.name),
            isComposite: isComposite,
            embedding: embedding,
          ),
    ];
    for (final name in parameters.keys) {
      if (!fields.any((field) => field.name == name)) {
        throw InvalidGenerationSourceError(
          'The parameter "$name" of the constructor of $className is no '
          'field, so a row read back could not give it: make it a final '
          'field (this.$name), or remove it.',
          element: parameters[name],
        );
      }
    }
    return fields;
  }

  FieldSpec _fieldOf({
    required FieldElement field,
    required String className,
    required Map<String, FormalParameterElement> parameters,
    required bool isKey,
    required bool isComposite,
    required List<String> embedding,
  }) {
    final name = field.name ?? '';
    Never refuse(String reason) =>
        throw InvalidGenerationSourceError('The field "$name" of $className $reason.', element: field);
    if (!field.isFinal || field.isLate) {
      refuse('is not final: a row is an immutable value, write final $name');
    }
    if (reservedNames.contains(name)) {
      refuse(
        'takes a name the generated typed columns use '
        '(${reservedNames.join(', ')}): rename it, and keep its column with '
        "@ColumnName('${snakeCase(name)}')",
      );
    }
    if (name.startsWith('_')) {
      refuse(
        'is private, so the generated code, a library of its own, could not '
        'read it, nor a named parameter set it: make it public, or a getter '
        'computed from the public fields',
      );
    }
    final parameter = parameters[name];
    if (parameter == null || !parameter.isNamed) {
      refuse(
        'is not a named parameter of the constructor of $className, so a '
        'row read back could not set it: add {required this.$name}',
      );
    }
    void refuseInEmbedded(String what) {
      if (embedding.isNotEmpty) {
        refuse(
          'is $what inside the embedded class $className: an embedded '
          'object holds values and other embedded objects only. Move the '
          'field to ${embedding.first}',
        );
      }
    }

    final type = field.type;
    if (checkers.convert.hasAnnotationOf(field) || _values.isValue(type)) {
      return ValueFieldReader(
        field: field,
        className: className,
        parameter: parameter,
        refuse: refuse,
      ).read(isKey: isKey, isComposite: isComposite, isEmbedded: embedding.isNotEmpty);
    }
    if (_refTargetOf(type) case final referred?) {
      refuseInEmbedded('a Ref<${referred.name}>');
      return KeyHolderFieldReader(
        field: field,
        parameter: parameter,
        target: referred,
        refuse: refuse,
        isKey: isKey,
      ).readRef();
    }
    if (type is InterfaceType && checkers.ref.isExactlyType(type)) {
      refuse(
        'is a Ref of ${type.typeArguments.single.getDisplayString()}, which '
        'is no @Table class: a Ref names a @Table model of the package',
      );
    }
    if (_tableClassOf(type) case final target?) {
      refuseInEmbedded('a ${target.name}, a @Table model,');
      return KeyHolderFieldReader(
        field: field,
        parameter: parameter,
        target: target,
        refuse: refuse,
        isKey: isKey,
      ).readRelation();
    }
    if (_listItemOf(type) case final item?) {
      refuseInEmbedded('a list of ${item.name}, a @Table model,');
      return readListField(field: field, parameter: parameter, item: item, refuse: refuse);
    }
    final embedded = _embeddableOf(type);
    if (embedded == null) {
      refuse(unsupportedTypeReason(className: className, type: type));
    }
    return _embeddedField(
      field: field,
      parameter: parameter,
      embedded: embedded,
      chain: [...embedding, className],
      refuse: refuse,
    );
  }

  EmbeddedField _embeddedField({
    required FieldElement field,
    required FormalParameterElement parameter,
    required ClassElement embedded,
    required List<String> chain,
    required FieldRefusal refuse,
  }) {
    final className = embedded.name ?? '';
    field.refuseAnnotations(
      refuse: refuse,
      refused: [...checkers.valueOnly, checkers.references, checkers.unique, checkers.renamedFrom],
      what: 'an embedded $className, whose own fields take these annotations',
    );
    if (field.type.nullabilitySuffix == NullabilitySuffix.question) {
      refuse(
        'is a $className?, an embedded object that may be null, which its '
        'columns cannot tell apart from an object whose fields are all '
        'null: make it a $className, with nullable fields when they may '
        'be missing',
      );
    }
    if (parameter.hasDefaultValue) {
      refuse(
        'is an embedded $className with a default value: give the object '
        'when the model is built',
      );
    }
    if (chain.contains(className)) {
      refuse(
        'is a $className, which embeds itself through ${chain.join(', ')}: '
        'an embedded object cannot hold an object of its own class',
      );
    }
    if (chain.length > maxDepth) {
      refuse(
        'embeds $className more than $maxDepth objects deep '
        '(${chain.join(', ')}): flatten some of these classes',
      );
    }
    try {
      checkRowClass(element: embedded, className: className, what: 'An embedded class');
      rowConstructorOf(element: embedded, className: className);
    } on InvalidGenerationSourceError catch (error) {
      refuse(
        'is a $className, which the table would embed in its columns, one '
        'per field, but cannot: ${error.message} A type that is no such '
        'class, such as a type of another package, is kept in one column '
        'by a @Convert(...) of a ColumnConverter',
      );
    }
    final column = field.columnName;
    if (!sqlIdentifier.isValid(column)) {
      refuse(
        "has the column name '$column', which is not lowercase letters, "
        'digits and underscores',
      );
    }
    final fields = fieldsOf(
      element: embedded,
      className: className,
      keyNames: const {},
      isComposite: false,
      embedding: chain,
    );
    if (fields.isEmpty) {
      refuse(
        'is an embedded $className, which has no field and so no column '
        'to keep: give $className a field, or remove this one',
      );
    }
    return EmbeddedField(
      name: field.name ?? '',
      isRequired: parameter.isRequired,
      column: column,
      className: className,
      libraryUri: '${embedded.library.uri}',
      fields: fields,
    );
  }

  /// The `@Table` class [type] names, or `null`.
  static ClassElement? _tableClassOf(DartType type) => switch (type) {
    InterfaceType(element: final ClassElement element) when checkers.table.hasAnnotationOf(element) => element,
    _ => null,
  };

  /// The `@Table` class a `Ref` of [type] names, or `null`.
  static ClassElement? _refTargetOf(DartType type) {
    if (type is! InterfaceType || !checkers.ref.isExactlyType(type)) {
      return null;
    }
    return _tableClassOf(type.typeArguments.single);
  }

  /// The `@Table` class of the items of [type], a `List`, or `null`.
  static ClassElement? _listItemOf(DartType type) {
    if (type is! InterfaceType || !type.isDartCoreList) return null;
    final item = type.typeArguments.single;
    if (item.nullabilitySuffix == NullabilitySuffix.question) return null;
    return _tableClassOf(item);
  }

  /// The plain class [type] names, which an embedded object may be, or
  /// `null` for a class of the Dart SDK, an enum or any other type.
  static ClassElement? _embeddableOf(DartType type) => switch (type) {
    InterfaceType(element: final ClassElement element) when !element.library.isInSdk && type.typeArguments.isEmpty =>
      element,
    _ => null,
  };
}
