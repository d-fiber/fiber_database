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
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:source_gen/source_gen.dart';

/// The annotations of a field of a `@Table` class, an embedded class or a
/// `@DatabaseView` class, as every reader of fields reads them.
extension AnnotatedFieldExtension on FieldElement {
  /// The column of this field: its `@ColumnName`, else its name in
  /// snake_case.
  String get columnName => switch (checkers.columnName.firstAnnotationOf(this)) {
    final annotation? => ConstantReader(annotation).read('name').stringValue,
    null => snakeCase(name ?? ''),
  };

  /// The old column of this field, from `@RenamedFrom`, in snake_case, or
  /// `null`.
  ///
  /// Stops the build through [refuse] when the old name is no SQL name.
  String? renamedColumn(FieldRefusal refuse) {
    final annotation = checkers.renamedFrom.firstAnnotationOf(this);
    if (annotation == null) return null;
    final name = snakeCase(ConstantReader(annotation).read('name').stringValue);
    if (!sqlIdentifier.isValid(name)) {
      refuse(
        "is @RenamedFrom('$name'), which is not lowercase letters, digits "
        'and underscores once in snake_case',
      );
    }
    return name;
  }

  /// Stops the build through [refuse] when this field, which is [what],
  /// has one of the annotations [refused].
  void refuseAnnotations({required FieldRefusal refuse, required List<TypeChecker> refused, required String what}) {
    for (final checker in refused) {
      final annotation = checker.firstAnnotationOf(this);
      if (annotation != null) {
        refuse(
          'is $what, which takes no @${annotation.type?.element?.name}(): '
          'remove it',
        );
      }
    }
  }
}
