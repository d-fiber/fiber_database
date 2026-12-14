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
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/annotated_field.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';

/// The field [field], set by [parameter] of the constructor, a `List` of
/// the `@Table` model [item], kept in a table of its own that holds the
/// key of its owner and the key of each item, in order.
///
/// Stops the build through [refuse] when the list may be null, has a
/// default other than `const []`, or takes an annotation of a column.
ListField readListField({
  required FieldElement field,
  required FormalParameterElement parameter,
  required ClassElement item,
  required FieldRefusal refuse,
}) {
  field.refuseAnnotations(
    refuse: refuse,
    refused: [...Checkers.valueOnly, Checkers.references, Checkers.unique, Checkers.columnName, Checkers.renamedFrom],
    what: 'a list, kept in a table of its own',
  );
  if (field.type.nullabilitySuffix == NullabilitySuffix.question) {
    refuse(
      'is a List<${item.name}>?, but a list is never null: an empty list '
      'stands for no item, make it a List<${item.name}> with the default '
      'const []',
    );
  }
  final defaultValue = parameter.hasDefaultValue ? parameter.computeConstantValue() : null;
  if (defaultValue != null && defaultValue.toListValue()?.isEmpty != true) {
    refuse(
      'is a list whose default is not empty: the only default a list takes '
      'is const []',
    );
  }
  return ListField(
    name: field.name ?? '',
    isRequired: parameter.isRequired,
    target: item.name ?? '',
    defaultCode: defaultValue == null ? null : 'const []',
  );
}
