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
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/annotated_field.dart';
import 'package:fiber_database/src/builder/read/field/value_field_reader.dart';
import 'package:fiber_database/src/builder/read/field/value_type_reader.dart';
import 'package:fiber_database/src/builder/read/row_class.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/view_spec.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:source_gen/source_gen.dart';

/// Reads a `@DatabaseView` class into a [ViewSpec], or stops the build with
/// an [InvalidGenerationSourceError] that says what to change.
final class ViewReader {
  static const ValueTypeReader _values = ValueTypeReader();

  /// A reader of views.
  const ViewReader();

  /// The view of [element], annotated with `@DatabaseView`.
  ViewSpec read(ClassElement element) {
    final className = element.name ?? '';
    if (Checkers.table.hasAnnotationOf(element)) {
      throw InvalidGenerationSourceError(
        '$className is both a @Table and a @DatabaseView: a class is the row '
        'of a table or of a view, keep one of the two.',
        element: element,
      );
    }
    checkRowClass(element: element, className: className, what: '@DatabaseView');
    final annotation = ConstantReader(Checkers.view.firstAnnotationOf(element));
    final name = annotation.read('name').stringValue;
    if (!SqlIdentifier.isValid(name)) {
      throw InvalidGenerationSourceError(
        "@DatabaseView(name: '$name') on $className must be lowercase "
        'letters, digits and underscores: it names the view and its getter.',
        element: element,
      );
    }
    final query = annotation.read('query').stringValue.trim();
    if (!RegExp(r'^(select|with)\b', caseSensitive: false).hasMatch(query)) {
      throw InvalidGenerationSourceError(
        '@DatabaseView(query: ...) on $className is not a SELECT: a view '
        'reads rows, its query starts with SELECT or WITH.',
        element: element,
      );
    }
    final constructor = rowConstructorOf(element: element, className: className);
    final parameters = {for (final parameter in constructor.formalParameters) parameter.name ?? '': parameter};
    final fields = <ValueField>[];
    for (final field in element.fields) {
      if (field.isStatic || !field.isOriginDeclaration) continue;
      fields.add(rowField(field: field, className: className, parameters: parameters, what: '@DatabaseView'));
    }
    if (fields.isEmpty) {
      throw InvalidGenerationSourceError(
        '$className has no field: a row of a view holds the columns it '
        'reads, one field each.',
        element: element,
      );
    }
    return ViewSpec(
      className: className,
      libraryUri: '${element.library.uri}',
      viewName: name,
      query: query,
      fields: fields,
    );
  }

  /// The field [field] of the row class [className], built by
  /// [parameters], which holds one value read from a column: [what] names
  /// the annotation in the refusals.
  static ValueField rowField({
    required FieldElement field,
    required String className,
    required Map<String, FormalParameterElement> parameters,
    required String what,
  }) {
    final name = field.name ?? '';
    Never refuse(String reason) =>
        throw InvalidGenerationSourceError('The field "$name" of $className $reason.', element: field);
    if (!field.isFinal || field.isLate) {
      refuse('is not final: a row is an immutable value, write final $name');
    }
    final parameter = parameters[name];
    if (parameter == null || !parameter.isNamed) {
      refuse(
        'is not a named parameter of the constructor of $className, so a '
        'row read back could not set it: add {required this.$name}',
      );
    }
    if (!Checkers.convert.hasAnnotationOf(field) && !_values.isValue(field.type)) {
      refuse(
        'is a ${field.type.getDisplayString()}: a row of $what holds values '
        '(${ValueTypeReader.allowedTypes}), or a type kept by @Convert',
      );
    }
    field.refuseAnnotations(
      refuse: refuse,
      refused: [
        Checkers.primaryKey,
        Checkers.unique,
        Checkers.indexedAnnotation,
        Checkers.references,
        Checkers.defaultValue,
        Checkers.createdAt,
        Checkers.updatedAt,
        Checkers.version,
        Checkers.rule,
        Checkers.searchable,
        Checkers.renamedFrom,
      ],
      what: 'read from the rows of $what, which',
    );
    return ValueFieldReader(
      field: field,
      className: className,
      parameter: parameter,
      refuse: refuse,
    ).read(isKey: false, isComposite: false, isEmbedded: false);
  }
}
