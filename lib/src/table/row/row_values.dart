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

import 'dart:typed_data';

import 'package:fiber_database/src/error/database_setup_error.dart';

/// The values of one row read by a table, in the order of its columns,
/// which the generated code reads back as their Dart types.
///
/// Each column only holds the type it declares, so each getter can cast
/// its value safely.
extension type const RowValues(List<Object?> values) {
  /// Whether the value at [index] is null.
  bool isNull(int index) => values[index] == null;

  /// The value at [index] as stored, never null: the key of a row, by
  /// which its lists are found.
  Object encoded(int index) => values[index]!;

  /// The `int` at [index].
  int integer(int index) => values[index]! as int;

  /// The `int` at [index], or null.
  int? nullableInteger(int index) => values[index] as int?;

  /// The `double` at [index].
  double real(int index) => values[index]! as double;

  /// The `double` at [index], or null.
  double? nullableReal(int index) => values[index] as double?;

  /// The `bool` kept as 0 or 1 at [index].
  bool boolean(int index) => values[index] != 0;

  /// The `bool` at [index], or null.
  bool? nullableBoolean(int index) => values[index] == null ? null : boolean(index);

  /// The `String` at [index].
  String text(int index) => values[index]! as String;

  /// The `String` at [index], or null.
  String? nullableText(int index) => values[index] as String?;

  /// The `DateTime` kept as microseconds since the epoch at [index], in
  /// UTC.
  DateTime dateTime(int index) => DateTime.fromMicrosecondsSinceEpoch(integer(index), isUtc: true);

  /// The `DateTime` at [index], or null.
  DateTime? nullableDateTime(int index) => values[index] == null ? null : dateTime(index);

  /// The `Duration` kept as microseconds at [index].
  Duration duration(int index) => Duration(microseconds: integer(index));

  /// The `Duration` at [index], or null.
  Duration? nullableDuration(int index) => values[index] == null ? null : duration(index);

  /// The bytes at [index].
  Uint8List blob(int index) => values[index]! as Uint8List;

  /// The bytes at [index], or null.
  Uint8List? nullableBlob(int index) => values[index] as Uint8List?;

  /// The value of [choices] whose name is at [index].
  ///
  /// Throws a [DatabaseUnknownValueError] when no value of [choices]
  /// has that name anymore, after a value was removed from the enum.
  E enumeration<E extends Enum>({required int index, required List<E> choices}) {
    final name = text(index);
    for (final choice in choices) {
      if (choice.name == name) return choice;
    }
    throw DatabaseUnknownValueError(value: name, choices: choices);
  }

  /// The value of [choices] whose name is at [index], or null.
  E? nullableEnumeration<E extends Enum>({required int index, required List<E> choices}) =>
      values[index] == null ? null : enumeration(index: index, choices: choices);

  /// The value of [choices] whose index is at [index], for an enum kept by
  /// `@EnumAs.index()`.
  ///
  /// Throws a [DatabaseUnknownValueError] when no value of [choices] has
  /// that index anymore, after a value was removed from the enum.
  E enumIndex<E extends Enum>({required int index, required List<E> choices}) {
    final position = integer(index);
    if (position < 0 || position >= choices.length) {
      throw DatabaseUnknownValueError(value: '$position', choices: choices);
    }
    return choices[position];
  }

  /// The value of [choices] whose index is at [index], or null.
  E? nullableEnumIndex<E extends Enum>({required int index, required List<E> choices}) =>
      values[index] == null ? null : enumIndex(index: index, choices: choices);
}
