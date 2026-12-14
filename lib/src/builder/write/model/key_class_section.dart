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

import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The class of the key of a model whose key is several columns.
final class KeyClassSection extends ModelSection {
  /// The section written with [tables].
  KeyClassSection(super.tables);

  @override
  bool includes(ModelSpec model) => model.isKeyComposite;

  @override
  void write(ModelSpec model) {
    final key = model.keyClassName;
    final fields = model.keyFields;
    code
      ..writeln()
      ..writeln(
        '/// The key of a [${model.className}]: the values of '
        '${fields.map((field) => '[${model.className}.${field.name}]').join(', ')}.',
      )
      ..writeln('final class $key {')
      ..writeln('  /// The key of these values.')
      ..writeln('  const $key({');
    for (final field in fields) {
      code.writeln('    required this.${field.name},');
    }
    code.writeln('  });');
    for (final field in fields) {
      code
        ..writeln()
        ..writeln('  /// The key part of [${model.className}.${field.name}].')
        ..writeln('  final ${tables.keyTypeOf(field).code} ${field.name};');
    }
    code
      ..writeln()
      ..writeln('  @override')
      ..writeln(
        '  bool operator ==(Object other) => other is $key && '
        '${fields.map((field) => 'other.${field.name} == ${field.name}').join(' && ')};',
      )
      ..writeln()
      ..writeln('  @override')
      ..writeln('  int get hashCode => Object.hash(${fields.map((field) => field.name).join(', ')});')
      ..writeln('}');
  }
}
