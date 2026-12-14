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

/// The draft of a model whose key the table gives: the model without its
/// key, which an insert takes.
final class DraftSection extends ModelSection {
  /// The section written with [tables].
  DraftSection(super.tables);

  @override
  bool includes(ModelSpec model) => model.isDraftUsed;

  @override
  void write(ModelSpec model) {
    final draft = model.draftName;
    code
      ..writeln()
      ..writeln(
        '/// A new [${model.className}], before the table gives its '
        '${model.key.name}: what an insert takes.',
      )
      ..writeln('final class $draft {')
      ..writeln('  /// A new row with these values.');
    final fields = model.draftFields;
    String parameter({required FieldSpec field, required bool isNamed}) {
      final defaultCode = field.defaultCode;
      final isNow = field is ValueField && field.isDefaultNow;
      if (field.isRequired && defaultCode == null && !isNow) {
        return isNamed ? 'required this.${field.name}' : 'this.${field.name}';
      }
      final value = defaultCode == null || isNow ? '' : ' = $defaultCode';
      return isNamed ? 'this.${field.name}$value' : '[this.${field.name}$value]';
    }

    if (fields.isEmpty) {
      code.writeln('  const $draft();');
    } else if (fields.length == 1) {
      code.writeln('  const $draft(${parameter(field: fields.single, isNamed: false)});');
    } else {
      code.writeln('  const $draft({');
      for (final field in fields) {
        code.writeln('    ${parameter(field: field, isNamed: true)},');
      }
      code.writeln('  });');
    }
    for (final field in fields) {
      final isNow = field is ValueField && field.isDefaultNow;
      code
        ..writeln()
        ..writeln(
          isNow
              ? '  /// The value of [${model.className}.${field.name}], the '
                    'time of the insert when it is `null`.'
              : '  /// The value of [${model.className}.${field.name}].',
        )
        ..writeln('  final ${tables.typeOf(field)}${isNow ? '?' : ''} ${field.name};');
    }
    code.writeln('}');
  }
}
