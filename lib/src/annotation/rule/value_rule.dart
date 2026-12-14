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

import 'package:meta/meta.dart';
import 'package:meta/meta_meta.dart';

/// A rule the value of a field must follow, checked before each write.
///
/// Use one to keep bad input out of a table, such as an empty title. A
/// write that breaks a rule writes nothing and returns `Rejected` with
/// `WriteConflict.invalid`, naming the field and the rule, so the screen
/// can show the error. Rows already stored are not checked again, so a rule
/// can be tightened in a later version. A null value follows every rule.
///
/// The rules are [TextLength], [Range] and [Matches].
@Target({TargetKind.field})
@immutable
sealed class ValueRule {
  const ValueRule();

  /// Whether [value], as stored and never null, follows this rule.
  bool accepts(Object value);

  /// This rule in words, as a rejection shows it.
  String get description;
}

/// The length of a text, in characters, between [min] and [max].
///
/// ```dart
/// @TextLength(min: 1, max: 80)
/// final String title;
/// ```
final class TextLength extends ValueRule {
  /// The fewest characters.
  final int min;

  /// The most characters, or `null` for no limit.
  final int? max;

  /// A length from [min] to [max] characters, both included, without upper
  /// bound when [max] is `null`.
  const TextLength({this.min = 0, this.max});

  @override
  bool accepts(Object value) {
    if (value is! String) return true;
    final length = value.runes.length;
    final max = this.max;
    return length >= min && (max == null || length <= max);
  }

  @override
  String get description => max == null ? 'at least $min characters' : 'from $min to $max characters';
}

/// A number between [min] and [max].
///
/// ```dart
/// @Range(min: 0, max: 5)
/// final int stars;
/// ```
final class Range extends ValueRule {
  /// The smallest number, or `null` for no lower bound.
  final num? min;

  /// The greatest number, or `null` for no upper bound.
  final num? max;

  /// A number from [min] to [max], both included, a `null` bound left
  /// open.
  const Range({this.min, this.max});

  @override
  bool accepts(Object value) {
    if (value is! num) return true;
    final min = this.min;
    final max = this.max;
    return (min == null || value >= min) && (max == null || value <= max);
  }

  @override
  String get description => 'a number from ${min ?? 'any'} to ${max ?? 'any'}';
}

/// A text that matches the regular expression [pattern] as a whole.
///
/// The pattern runs in Unicode mode, so it counts characters as a person
/// does: `.` and `{2,10}` count an emoji or an accented letter once, and
/// `\p{L}` matches a letter of any alphabet. Unicode mode is also stricter:
/// a needless escape such as `\-` outside brackets is refused.
///
/// ```dart
/// @Matches(r'[A-Z]{2}')
/// final String country;
///
/// @Matches(r'\p{L}{1,20}')
/// final String firstName; // 'Zoë', 'Łukasz', '美咲'
/// ```
final class Matches extends ValueRule {
  static final Map<String, RegExp> _compiled = {};

  /// The regular expression, in the syntax of `RegExp`.
  final String pattern;

  /// A text matching [pattern] from its first character to its last.
  const Matches(this.pattern);

  @override
  bool accepts(Object value) =>
      value is! String || (_compiled[pattern] ??= RegExp('^(?:$pattern)\$', unicode: true)).hasMatch(value);

  @override
  String get description => 'a text matching $pattern';
}
