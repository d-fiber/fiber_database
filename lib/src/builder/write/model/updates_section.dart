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

import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';

/// The typed updates of a model: a setter per field but the key, the
/// lists and the fields the table keeps, and an `increment` per number.
final class UpdatesSection extends ModelSection {
  /// The section written with [tables].
  UpdatesSection(super.tables);

  @override
  void write(ModelSpec model) {
    final updates = model.updatesName;
    code
      ..writeln()
      ..writeln(
        '/// The values an update of [${model.className}] sets, one setter per '
        'field but the key, the lists and the fields the table keeps.',
      )
      ..writeln('final class $updates extends db.Updates<$updates> {')
      ..writeln('  /// The values of an update, empty.')
      ..writeln('  $updates();');
    for (final field in model.fields) {
      if (!_isUpdatable(field)) continue;
      final assignments = tables.columns.ofFields(fields: [field], prefix: '', receiver: '_');
      final writes = assignments
          .map(
            (column) =>
                _assignment(column: column.schema.name, value: column.write.replaceAll('_.${field.name}', 'value')),
          )
          .toList();
      code
        ..writeln()
        ..writeln('  /// Sets [${model.className}.${field.name}] to [value].')
        ..writeln(
          '  $updates ${field.name}(${tables.typeOf(field)} value) => '
          '${writes.join('..')};',
        );
      if (field is ValueField && _isIncrementable(field)) {
        final type = field.type.kind == ValueKind.integer ? 'int' : 'double';
        code
          ..writeln()
          ..writeln(
            '  /// Adds [by] to [${model.className}.${field.name}] in the '
            'database.',
          )
          ..writeln(
            '  $updates increment${upperFirst(field.name)}($type by) => '
            "increase(name: '${field.column}', delta: by);",
          );
      }
    }
    code.writeln('}');
  }

  /// Whether [field] has a setter in the typed updates: neither
  /// a key, nor a list, nor a field the table keeps.
  static bool _isUpdatable(FieldSpec field) => switch (field) {
    ListField() => false,
    ValueField(:final isPrimary) when isPrimary => false,
    ValueField(:final isMaintained) when isMaintained => false,
    KeyHolderField(:final isPrimary) when isPrimary => false,
    _ => true,
  };

  static String _assignment({required String column, required String value}) =>
      "assign(name: '$column', value: $value)";

  static bool _isIncrementable(ValueField field) =>
      field.type.representation == null &&
      field.type.converter == null &&
      (field.type.kind == ValueKind.integer || field.type.kind == ValueKind.real);
}
