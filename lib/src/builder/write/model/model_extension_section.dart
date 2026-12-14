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

/// The extension of a model with its `copyWith`, and its `ref` when
/// another model refers to it.
final class ModelExtensionSection extends ModelSection {
  /// The section written with [tables].
  ModelExtensionSection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.className;
    final fields = model.fields;
    String parameterType(FieldSpec field) {
      final type = tables.typeOf(field);
      return type.endsWith('?') ? '$type Function()?' : '$type?';
    }

    String argument(FieldSpec field) {
      final type = tables.typeOf(field);
      return type.endsWith('?')
          ? '${field.name}: ${field.name} == null ? this.${field.name} : '
                '${field.name}()'
          : '${field.name}: ${field.name} ?? this.${field.name}';
    }

    code
      ..writeln()
      ..writeln('/// The copies of a [$name].')
      ..writeln('extension ${model.modelExtensionName} on $name {')
      ..writeln(
        '  /// A copy of this row with the given values; a nullable field '
        'takes a function, `() => null` to clear it.',
      );
    if (fields.length == 1) {
      code.writeln(
        '  $name copyWith([${parameterType(fields.single)} '
        '${fields.single.name}]) => $name(${argument(fields.single)});',
      );
    } else {
      code.writeln('  $name copyWith({');
      for (final field in fields) {
        code.writeln('    ${parameterType(field)} ${field.name},');
      }
      code.writeln('  }) => $name(');
      for (final field in fields) {
        code.writeln('    ${argument(field)},');
      }
      code.writeln('  );');
    }
    if (tables.isReferenced(name)) {
      code
        ..writeln()
        ..writeln('  /// The reference to this row, which a `Ref` field holds.')
        ..writeln('  db.Ref<$name> get ref => db.Ref<$name>(${model.key.name});');
    }
    code.writeln('}');
  }
}
