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

import 'package:fiber_database/src/builder/spec/model/converter_spec.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:meta/meta.dart';

/// The type of a value field of a `@Table` class, or of an embedded class,
/// as the generated code writes and reads it.
///
/// [code] names the type in the generated file, without its `?`. For an
/// extension type, [representation] is the getter of the value it wraps,
/// and [isConstructible] says whether its public unnamed constructor takes
/// that value, else a row is read back by a cast.
@immutable
final class FieldType {
  /// The type, without its `?`.
  final String code;

  /// What the value is, which decides its column and how it is written.
  final ValueKind kind;

  /// Whether the field takes null.
  final bool isNullable;

  /// The enum the value is, or wraps, for [ValueKind.enumeration].
  final String? enumCode;

  /// The getter of the value an extension type wraps, or `null` for a type
  /// that is no extension type.
  final String? representation;

  /// Whether an extension type is built back from its value with its
  /// constructor, rather than a cast.
  final bool isConstructible;

  /// The libraries the generated file imports to name this type and its
  /// enum, `dart:core` left out.
  final List<String> libraries;

  /// The converter of a `@Convert` field, whose stored value is of [kind],
  /// or `null`.
  final ConverterSpec? converter;

  /// The type named [code] holding values of [kind].
  const FieldType({
    required this.code,
    required this.kind,
    required this.isNullable,
    this.enumCode,
    this.representation,
    this.isConstructible = false,
    this.libraries = const [],
    this.converter,
  });

  /// Whether the values of this type have an order a query may compare:
  /// never for a converted value, whose stored order may differ.
  bool get isOrdered => converter == null && kind.isOrdered;

  /// The type as a declaration writes it, with its `?`.
  String get declaration => isNullable ? '$code?' : code;

  /// The function that reads a value of this type from the first value of
  /// a `RowValues`, for an aggregate or a projection.
  String get decoderCode => '(db.RowValues row) => ${readCode('0')}';

  /// The method of `RowValues` that reads the value of this type.
  String get reader {
    final base = switch (kind) {
      ValueKind.integer => 'integer',
      ValueKind.real => 'real',
      ValueKind.boolean => 'boolean',
      ValueKind.text => 'text',
      ValueKind.dateTime => 'dateTime',
      ValueKind.duration => 'duration',
      ValueKind.blob => 'blob',
      ValueKind.enumeration => 'enumeration',
      ValueKind.enumIndex => 'enumIndex',
    };
    return isNullable ? 'nullable${base[0].toUpperCase()}${base.substring(1)}' : base;
  }

  /// This type, taking null.
  FieldType get nullable => FieldType(
    code: code,
    kind: kind,
    isNullable: true,
    enumCode: enumCode,
    representation: representation,
    isConstructible: isConstructible,
    libraries: libraries,
    converter: converter,
  );

  /// The code that reads the value at the index [index], an expression, of
  /// the row `row`.
  String readCode(String index) {
    final arguments = kind == ValueKind.enumeration || kind == ValueKind.enumIndex
        ? 'index: $index, choices: $enumCode.values'
        : index;
    final read = 'row.$reader($arguments)';
    if (converter case final converter?) {
      final convert = '${converter.code}.fromSql';
      return isNullable ? 'switch ($read) { null => null, final value => $convert(value) }' : '$convert($read)';
    }
    if (representation == null) return read;
    String wrap(String value) => isConstructible ? '$code($value)' : '$value as $code';
    if (!isNullable) return wrap(read);
    return 'switch ($read) { null => null, final value => ${wrap('value')} }';
  }

  /// The code that writes [value], an expression of this type, as SQLite
  /// stores it.
  String writeCode(String value) {
    if (converter case final converter?) {
      final convert = '${converter.code}.toSql';
      return isNullable ? 'switch ($value) { null => null, final value => $convert(value) }' : '$convert($value)';
    }
    final unwrapped = representation == null ? value : '$value${isNullable ? '?' : ''}.$representation';
    final helper = switch (kind) {
      ValueKind.integer || ValueKind.real || ValueKind.text || ValueKind.blob => null,
      ValueKind.boolean => 'boolean',
      ValueKind.dateTime => 'dateTime',
      ValueKind.duration => 'duration',
      ValueKind.enumeration => 'enumeration',
      ValueKind.enumIndex => 'enumIndex',
    };
    if (helper == null) return unwrapped;
    final name = isNullable ? 'nullable${helper[0].toUpperCase()}${helper.substring(1)}' : helper;
    return 'db.SqlValues.$name($unwrapped)';
  }
}
