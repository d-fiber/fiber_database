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

import 'package:meta/meta_meta.dart';

/// The value a field takes when a new row leaves it out.
///
/// Use it on a field you add to a table that already has rows: they get
/// this value, and the generated draft makes the parameter optional.
///
/// ```dart
/// @Default.value(0)
/// final int views;
///
/// @Default.now()
/// final DateTime openedAt;
///
/// @Convert(MillisecondsConverter())
/// @Default.stored(0)
/// final Duration activeTime;
/// ```
@Target({TargetKind.field})
final class Default {
  /// The constant value, `null` for [Default.now] and [Default.stored].
  final Object? value;

  /// The stored value of [Default.stored], or `null`.
  final Object? stored;

  /// Whether the field takes the time of the insert.
  final bool isNow;

  /// The constant [value], of the type of the field: an `int`, a `double`,
  /// a `bool`, a `String`, a `Duration`, an enum value, or an extension
  /// type over one of them.
  const Default.value(Object this.value) : stored = null, isNow = false;

  /// The time of the insert, for a `DateTime` field.
  const Default.now() : value = null, stored = null, isNow = true;

  /// The default of a `@Convert` field, written as its converter stores
  /// it: an `int`, a `double` or a `String`.
  ///
  /// Give the constructor parameter the matching Dart value too, such as
  /// `this.activeTime = Duration.zero` for a stored `0`.
  const Default.stored(Object this.stored) : value = null, isNow = false;
}
