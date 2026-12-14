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
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:source_gen/source_gen.dart';

/// The names SQLite gives to the row id of every table but a `WITHOUT
/// ROWID` one, which a column would hide from the search and the pages.
const Set<String> _rowIdNames = {'rowid', 'oid', '_rowid_'};

/// Stops the build when two fields of [className], [element], share a
/// column, embedded fields included, when a column takes a name of the
/// row id, or when a field takes the name of the generated `increment` of
/// another one.
void checkColumns({required ClassElement element, required String className, required List<FieldSpec> fields}) {
  final seen = <String>{};
  void claim(String column) {
    if (_rowIdNames.contains(column)) {
      throw InvalidGenerationSourceError(
        'A field of $className has the column "$column", a name SQLite '
        'gives to the row id of each row: the search and the pages of the '
        'table read the row id by that name, and would read the field '
        "instead. Give the field another name with @ColumnName('...').",
        element: element,
      );
    }
    if (!seen.add(column)) {
      throw InvalidGenerationSourceError(
        'Two fields of $className have the column "$column": give one of '
        'them another name with @ColumnName.',
        element: element,
      );
    }
  }

  void walk({required List<FieldSpec> fields, required String prefix}) {
    for (final field in fields) {
      switch (field) {
        case ValueField(:final column):
        case KeyHolderField(:final column):
          claim('$prefix$column');
        case EmbeddedField(:final column, fields: final inner):
          walk(fields: inner, prefix: '$prefix${column}_');
        case ListField():
          break;
      }
    }
  }

  walk(fields: fields, prefix: '');
  for (final field in fields) {
    final increment = 'increment${upperFirst(field.name)}';
    if (fields.any((other) => other.name == increment)) {
      throw InvalidGenerationSourceError(
        'The field "$increment" of $className takes the name of the '
        'generated update that adds to "${field.name}": rename it.',
        element: element,
      );
    }
  }
}
