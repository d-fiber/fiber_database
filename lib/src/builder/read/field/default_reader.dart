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

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/field_defaults.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/read/field/value_type_reader.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';

/// Reads the default of a value field: `@Default.value`, `@Default.now()`,
/// `@Default.stored` for a converted field, or the default of its
/// constructor parameter, as the draft and the column both need it.
final class DefaultReader {
  /// The SQL default of `@Default.now()`: the time of the insert, in
  /// microseconds since the epoch, as a `DateTime` column keeps it.
  static const String nowSql = "(CAST((julianday('now') - 2440587.5) * 86400000000 AS INTEGER))";
  static const ValueTypeReader _values = ValueTypeReader();

  /// The field.
  final FieldElement field;

  /// The parameter of the constructor that sets it.
  final FormalParameterElement parameter;

  /// Stops the build with a reason about [field].
  final FieldRefusal refuse;

  /// The reader of the default of [field], set by [parameter] of the
  /// constructor, whose refusals go through [refuse].
  const DefaultReader({required this.field, required this.parameter, required this.refuse});

  String get _name => field.name ?? '';

  /// The defaults of the field, of [type], the key of its model when
  /// [isKey]: its `@Default`, or the default of its constructor parameter.
  ///
  /// Stops the build through [refuse] when the field has both, a default
  /// on a key, a `@Default.now()` on another type than a `DateTime`, or a
  /// default the builder cannot store for a converted field.
  FieldDefaults read({required FieldType type, required bool isKey}) {
    final annotation = Checkers.defaultValue.firstAnnotationOf(field);
    final ownDefault = parameter.hasDefaultValue ? parameter.computeConstantValue() : null;
    final isOwnDefaultSet = ownDefault != null && !ownDefault.isNull;
    final stored = annotation?.getField('stored');
    if (stored != null && !stored.isNull) {
      return _storedDefault(type: type, stored: stored, isOwnDefaultSet: isOwnDefaultSet);
    }
    if (annotation != null && isOwnDefaultSet) {
      refuse(
        'has both a default in its constructor and a @Default: keep one of '
        'the two',
      );
    }
    if (annotation == null) {
      if (ownDefault == null) return const FieldDefaults();
      if (type.converter != null && isOwnDefaultSet) {
        _refuseConvertedDefault(type);
      }
      return FieldDefaults(
        code: _values.defaultCode(value: ownDefault, type: type, refuse: refuse),
        sql: _values.defaultSql(value: ownDefault, type: type),
      );
    }
    if (isKey) {
      refuse(
        'is the key, which every row would share with a @Default: remove it, '
        'and give each key, or let the table give it',
      );
    }
    final isNow = annotation.getField('isNow')?.toBoolValue() ?? false;
    if (isNow) {
      if (type.kind != ValueKind.dateTime || type.isNullable || type.representation != null || type.converter != null) {
        refuse(
          'is @Default.now() but a ${type.declaration}: the time of the '
          'insert goes in a DateTime field, never null',
        );
      }
      return const FieldDefaults(sql: nowSql, isNow: true);
    }
    final value = annotation.getField('value');
    if (value == null || value.isNull) {
      refuse('has a @Default.value without a value');
    }
    if (type.converter != null) {
      _refuseConvertedDefault(type);
    }
    return FieldDefaults(
      code: _values.defaultCode(value: value, type: type, refuse: refuse),
      sql: _values.defaultSql(value: value, type: type),
    );
  }

  Never _refuseConvertedDefault(FieldType type) => refuse(
    'is converted by ${type.converter!.className}, whose stored value the '
    'builder cannot compute: keep the default of the constructor and give '
    'the value it is stored as with @Default.stored, such as '
    '`this.$_name = Duration.zero` with @Default.stored(0)',
  );

  /// The default of a converted field: [stored] as SQL, and the default
  /// of its constructor parameter, as written, for its draft.
  FieldDefaults _storedDefault({required FieldType type, required DartObject stored, required bool isOwnDefaultSet}) {
    final converter = type.converter;
    if (converter == null) {
      refuse(
        'has a @Default.stored, which gives the stored value of a @Convert '
        'field: give its value with @Default.value, or a default in its '
        'constructor',
      );
    }
    final code = parameter.defaultValueCode;
    if (!isOwnDefaultSet || code == null) {
      refuse(
        'has @Default.stored, but its constructor parameter has no default, '
        'which the draft takes and the stored value stands for: write '
        'this.$_name = <the value stored as ${stored.toIntValue() ?? stored.toDoubleValue() ?? stored.toStringValue()}>',
      );
    }
    final sql = switch (type.kind) {
      ValueKind.integer => stored.toIntValue()?.toString(),
      ValueKind.real => (stored.toDoubleValue() ?? stored.toIntValue()?.toDouble())?.toString(),
      ValueKind.text => switch (stored.toStringValue()) {
        final text? => "'${text.replaceAll("'", "''")}'",
        null => null,
      },
      _ => null,
    };
    if (sql == null || sql.contains('\u0000')) {
      refuse(
        'has a @Default.stored that is not a ${type.kind.name} without NUL '
        'character, the value ${converter.className} stores',
      );
    }
    return FieldDefaults(code: code, sql: sql);
  }
}
