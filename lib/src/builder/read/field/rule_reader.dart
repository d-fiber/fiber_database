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
import 'package:fiber_database/src/builder/code/dart_string.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';

/// The rules of [field], of [type], as the code of the `ValueRule` the
/// generated shape checks before each write: `@TextLength`, `@Range` and
/// `@Matches`.
///
/// Stops the build through [refuse] when a rule cannot hold for any value,
/// or does not check a value of [type].
List<String> readRules({required FieldElement field, required FieldType type, required FieldRefusal refuse}) => checkers
    .rule
    .annotationsOf(field)
    .map((annotation) => _ruleCodeOf(annotation: annotation, type: type, refuse: refuse))
    .toList();

String _ruleCodeOf({required DartObject annotation, required FieldType type, required FieldRefusal refuse}) {
  final name = annotation.type?.element?.name;
  final rule = _RuleAnnotation.named(name);
  if (rule == null || !rule.checks(type)) {
    refuse(
      'is a ${type.declaration}, which @$name does not check: '
      '@TextLength and @Matches check a String, @Range an int or a double',
    );
  }
  return rule.codeOf(annotation: annotation, refuse: refuse);
}

/// One of the rules of `database`, read from its annotation into the code
/// that builds it again in the generated shape.
sealed class _RuleAnnotation {
  const _RuleAnnotation();

  /// The rule whose class is [name], or `null` for another class.
  static _RuleAnnotation? named(String? name) => switch (name) {
    'TextLength' => const _TextLengthAnnotation(),
    'Range' => const _RangeAnnotation(),
    'Matches' => const _MatchesAnnotation(),
    _ => null,
  };

  /// Whether this rule checks a value of [type].
  bool checks(FieldType type);

  /// The code of the rule [annotation] holds, or a refusal through
  /// [refuse] when no value could follow it.
  String codeOf({required DartObject annotation, required FieldRefusal refuse});
}

/// `@TextLength`, which checks a text.
final class _TextLengthAnnotation extends _RuleAnnotation {
  const _TextLengthAnnotation();

  @override
  bool checks(FieldType type) => _isText(type);

  @override
  String codeOf({required DartObject annotation, required FieldRefusal refuse}) {
    final min = annotation.getField('min')?.toIntValue() ?? 0;
    final max = annotation.getField('max')?.toIntValue();
    if (min < 0 || (max != null && max < min)) {
      refuse(
        'has @TextLength(min: $min, max: $max), which no text follows: give '
        'a min of 0 or more and a max of at least min',
      );
    }
    return 'db.TextLength(min: $min${max == null ? '' : ', max: $max'})';
  }
}

/// `@Range`, which checks a number.
final class _RangeAnnotation extends _RuleAnnotation {
  const _RangeAnnotation();

  @override
  bool checks(FieldType type) =>
      (type.kind == ValueKind.integer || type.kind == ValueKind.real) && type.converter == null;

  @override
  String codeOf({required DartObject annotation, required FieldRefusal refuse}) {
    final min = _number(annotation.getField('min'));
    final max = _number(annotation.getField('max'));
    if (min == null && max == null) {
      refuse('has a @Range without min nor max: give one or both');
    }
    if (min != null && max != null && max < min) {
      refuse(
        'has @Range(min: $min, max: $max), which no number follows: '
        'give a max of at least min',
      );
    }
    final bounds = [if (min != null) 'min: $min', if (max != null) 'max: $max'];
    return 'db.Range(${bounds.join(', ')})';
  }

  static num? _number(DartObject? value) =>
      value == null || value.isNull ? null : (value.toIntValue() ?? value.toDoubleValue());
}

/// `@Matches`, which checks a text against a regular expression.
final class _MatchesAnnotation extends _RuleAnnotation {
  const _MatchesAnnotation();

  @override
  bool checks(FieldType type) => _isText(type);

  @override
  String codeOf({required DartObject annotation, required FieldRefusal refuse}) {
    final pattern = annotation.getField('pattern')?.toStringValue() ?? '';
    try {
      RegExp(pattern, unicode: true);
    } on FormatException catch (error) {
      refuse(
        'has @Matches(${dartString(pattern)}), which is no regular '
        'expression: ${error.message}',
      );
    }
    return 'db.Matches(${dartString(pattern)})';
  }
}

bool _isText(FieldType type) => type.kind == ValueKind.text && type.converter == null;
