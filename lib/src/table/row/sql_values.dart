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

/// The Dart values of the columns as stored, for the generated code.
///
/// A `DateTime` is kept as microseconds since the epoch in UTC, so that
/// two dates compare in the database as they do in Dart, whatever their
/// time zone, and a `Duration` as microseconds. A `bool` is kept as 0 or 1
/// and an enum as the name of its value, which survives a reordering of the
/// enum.
// ignore: avoid_classes_with_only_static_members
abstract final class SqlValues {
  /// [isTrue] as 0 or 1.
  static int boolean(bool isTrue) => isTrue ? 1 : 0;

  /// [isTrue] as 0 or 1, or null.
  static int? nullableBoolean(bool? isTrue) => isTrue == null ? null : boolean(isTrue);

  /// [value] as microseconds since the epoch, in UTC.
  static int dateTime(DateTime value) => value.microsecondsSinceEpoch;

  /// [value] as microseconds since the epoch, or null.
  static int? nullableDateTime(DateTime? value) => value?.microsecondsSinceEpoch;

  /// [value] as microseconds.
  static int duration(Duration value) => value.inMicroseconds;

  /// [value] as microseconds, or null.
  static int? nullableDuration(Duration? value) => value?.inMicroseconds;

  /// [value] as the name of its value.
  static String enumeration(Enum value) => value.name;

  /// [value] as the name of its value, or null.
  static String? nullableEnumeration(Enum? value) => value?.name;

  /// [value] as the index of its value, for `@EnumAs.index()`.
  static int enumIndex(Enum value) => value.index;

  /// [value] as the index of its value, or null.
  static int? nullableEnumIndex(Enum? value) => value?.index;
}
