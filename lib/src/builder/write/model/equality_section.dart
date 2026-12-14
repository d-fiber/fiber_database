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
import 'package:fiber_database/src/schema/sql/value_kind.dart';

/// The equality of a model by the values of its fields, and of each class
/// embedded in one.
final class EqualitySection extends ModelSection {
  /// The section written with [tables].
  EqualitySection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.className;
    code
      ..writeln()
      ..writeln(
        '/// The equality of a [$name] by the values of its fields, which the '
        'model takes with `with ${model.equalityName}`.',
      )
      ..writeln('base mixin ${model.equalityName} {')
      ..writeln('  @override')
      ..writeln('  bool operator ==(Object other) {')
      ..writeln('    final self = this as $name;')
      ..writeln(
        '    return other is $name && '
        '${model.fields.map(_equalityOf).join(' && ')};',
      )
      ..writeln('  }')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  int get hashCode {')
      ..writeln('    final self = this as $name;')
      ..writeln('    return Object.hashAll([${model.fields.map(_hashOf).join(', ')}]);')
      ..writeln('  }')
      ..writeln('}');
  }

  /// Writes the equality of the embedded class of [field].
  void writeEmbedded(EmbeddedField field) {
    final name = field.className;
    code
      ..writeln()
      ..writeln('bool _equal$name({required $name self, required $name other}) =>')
      ..writeln('    ${field.fields.map(_equalityOf).join(' && ')};')
      ..writeln()
      ..writeln(
        'int _hash$name($name self) => '
        'Object.hashAll([${field.fields.map(_hashOf).join(', ')}]);',
      );
  }

  /// The expression that compares [field] of `self` and `other`.
  String _equalityOf(FieldSpec field) {
    final a = 'self.${field.name}';
    final b = 'other.${field.name}';
    return switch (field) {
      ValueField(:final type) when type.kind == ValueKind.blob && type.converter == null =>
        'db.ValueEquality.bytes(a: $a, b: $b)',
      ListField() => 'db.ValueEquality.lists(a: $a, b: $b)',
      EmbeddedField(:final className) => '_equal$className(self: $a, other: $b)',
      _ => '$a == $b',
    };
  }

  /// The expression that hashes [field] of `self`.
  String _hashOf(FieldSpec field) {
    final a = 'self.${field.name}';
    return switch (field) {
      ValueField(:final type) when type.kind == ValueKind.blob && type.converter == null =>
        'db.ValueEquality.hashBytes($a)',
      ListField() => 'Object.hashAll($a)',
      EmbeddedField(:final className) => '_hash$className($a)',
      _ => a,
    };
  }
}
