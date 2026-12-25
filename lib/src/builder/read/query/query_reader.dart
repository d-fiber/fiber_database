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
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/read/field/value_type_reader.dart';
import 'package:fiber_database/src/builder/read/query/sql_parameters.dart';
import 'package:fiber_database/src/builder/read/row_class.dart';
import 'package:fiber_database/src/builder/read/view_reader.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/builder/spec/query/queries_spec.dart';
import 'package:fiber_database/src/builder/spec/query/query_answer.dart';
import 'package:fiber_database/src/builder/spec/query/query_method_spec.dart';
import 'package:fiber_database/src/builder/spec/query/query_parameter.dart';
import 'package:source_gen/source_gen.dart';

/// Reads an abstract interface class whose methods are `@SqlQuery`
/// statements into a [QueriesSpec], or stops the build with an
/// [InvalidGenerationSourceError] that says what to change.
final class QueryReader {
  static const ValueTypeReader _values = ValueTypeReader();

  /// A reader of the statements of one class.
  const QueryReader();

  /// Whether [element] declares a `@SqlQuery` method.
  static bool declaresQueries(ClassElement element) => element.methods.any(checkers.sqlQuery.hasAnnotationOf);

  /// The statements of [element].
  QueriesSpec read({required ClassElement element}) {
    final className = element.name ?? '';
    if (className.startsWith('_') || !element.isAbstract || !element.isInterface || element.typeParameters.isNotEmpty) {
      throw InvalidGenerationSourceError(
        '$className declares @SqlQuery methods, which go in a public, '
        'non-generic abstract interface class whose body the builder '
        'writes: write abstract interface class $className.',
        element: element,
      );
    }
    final methods = <QueryMethodSpec>[];
    for (final method in element.methods) {
      final annotation = checkers.sqlQuery.firstAnnotationOf(method);
      if (annotation == null) {
        if (!method.isAbstract || method.isStatic) continue;
        throw InvalidGenerationSourceError(
          'The method ${method.name} of $className has no @SqlQuery, so the '
          'builder cannot write its body: give it a statement, or a body.',
          element: method,
        );
      }
      methods.add(
        _method(method: method, className: className, sql: ConstantReader(annotation).read('sql').stringValue),
      );
    }
    return QueriesSpec(className: className, libraryUri: '${element.library.uri}', methods: methods);
  }

  QueryMethodSpec _method({required MethodElement method, required String className, required String sql}) {
    final name = method.name ?? '';
    Never refuse(String reason) =>
        throw InvalidGenerationSourceError('The @SqlQuery method $className.$name $reason.', element: method);
    if (!method.isAbstract || method.isStatic) {
      refuse('has a body or is static: the builder writes its body');
    }
    final trimmed = sql.trim();
    if (!RegExp(r'^(select|with)\b', caseSensitive: false).hasMatch(trimmed)) {
      refuse(
        'is not a SELECT: a @SqlQuery reads rows, its statement starts with '
        'SELECT or WITH; a write goes through the typed tables',
      );
    }
    final bound = SqlParameters.of(trimmed);
    final parameters = <QueryParameter>[];
    for (final parameter in method.formalParameters) {
      final parameterName = parameter.name ?? '';
      if (!parameter.isRequired) {
        refuse(
          'takes $parameterName, which is optional: each parameter of a '
          '@SqlQuery is bound, so it is required, positional or named',
        );
      }
      if (!_values.isValue(parameter.type)) {
        refuse(
          'takes $parameterName, a ${parameter.type.getDisplayString()}: a '
          'parameter is a value (${ValueTypeReader.allowedTypes})',
        );
      }
      parameters.add(
        QueryParameter(
          name: parameterName,
          type: _values.read(
            type: parameter.type,
            notStorable: 'is a parameter the statement cannot bind',
            refuse: refuse,
          ),
          isNamed: parameter.isNamed,
        ),
      );
    }
    for (final used in bound.names.toSet()) {
      if (!parameters.any((parameter) => parameter.name == used)) {
        refuse(
          'binds :$used, which is no parameter of the method: add a '
          'parameter $used, or remove :$used from the statement',
        );
      }
    }
    for (final parameter in parameters) {
      if (!bound.names.contains(parameter.name)) {
        refuse(
          'takes ${parameter.name}, which the statement never binds: write '
          ':${parameter.name} in it, or remove the parameter',
        );
      }
    }
    final answer = _answerOf(type: method.returnType, refuse: refuse);
    final row = answer.row;
    final rowElement = row.element;
    FieldType? rowType;
    var rowFields = const <ValueField>[];
    String? rowClass;
    String? rowLibrary;
    if (_values.isValue(row)) {
      rowType = _values.read(type: row, notStorable: 'is a row the statement cannot answer', refuse: refuse);
    } else if (rowElement is ClassElement &&
        !rowElement.library.isInSdk &&
        rowElement.isFinal &&
        !rowElement.isAbstract) {
      rowClass = rowElement.name ?? '';
      rowLibrary = '${rowElement.library.uri}';
      final constructor = rowConstructorOf(element: rowElement, className: rowClass);
      final constructorParameters = {
        for (final parameter in constructor.formalParameters) parameter.name ?? '': parameter,
      };
      rowFields = [
        for (final field in rowElement.fields)
          if (!field.isStatic && field.isOriginDeclaration)
            ViewReader.rowField(
              field: field,
              className: rowClass,
              parameters: constructorParameters,
              what: 'a @SqlQuery',
            ),
      ];
    } else {
      refuse(
        'answers rows of ${row.getDisplayString()}: a row is a value '
        '(${ValueTypeReader.allowedTypes}) or a final class whose fields '
        'are values',
      );
    }
    return QueryMethodSpec(
      name: name,
      sql: bound.sql,
      order: bound.names,
      parameters: parameters,
      answer: answer.answer,
      rowType: rowType,
      rowClass: rowClass,
      rowLibrary: rowLibrary,
      rowFields: rowFields,
    );
  }

  static _Answer _answerOf({required DartType type, required FieldRefusal refuse}) {
    if (type is InterfaceType && type.isDartCoreList) {
      return _Answer(answer: QueryAnswer.list, row: type.typeArguments.single);
    }
    if (type is InterfaceType && type.isDartAsyncStream) {
      final list = type.typeArguments.single;
      if (list is InterfaceType && list.isDartCoreList) {
        return _Answer(answer: QueryAnswer.stream, row: list.typeArguments.single);
      }
    }
    if (type.nullabilitySuffix == NullabilitySuffix.question && type is InterfaceType) {
      return _Answer(answer: QueryAnswer.first, row: type.element.thisType);
    }
    refuse(
      'answers a ${type.getDisplayString()}: a @SqlQuery answers a List of '
      'its rows, the first row or null with a nullable type, or a '
      'Stream of a List',
    );
  }
}

/// How a method answers its rows, and the type of a row.
final class _Answer {
  final QueryAnswer answer;
  final DartType row;

  const _Answer({required this.answer, required this.row});
}
