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

import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

/// The rows of one table, as a backup keeps them: its columns, and the
/// values of each row in their order.
///
/// In JSON, a value is a number, a text or null, bytes are
/// `{"blob": "<base64>"}`, and an infinite number `{"real": "Infinity"}`.
@immutable
final class TableExport {
  /// The name of the table.
  final String table;

  /// Its columns, in the order of the values of each row.
  final List<String> columns;

  /// Its rows, each one a value per column: an `int`, a `double`, a
  /// `String`, a `Uint8List` or null.
  final List<List<Object?>> rows;

  /// The rows [rows] of the table [table], whose columns are [columns].
  const TableExport({required this.table, required this.columns, required this.rows});

  /// The table read back from [json].
  ///
  /// Throws a [FormatException] when [json] is not a table this class
  /// wrote.
  factory TableExport.fromJson(Map<String, Object?> json) {
    final table = json['table'];
    final columns = json['columns'];
    final rows = json['rows'];
    if (table is! String || columns is! List<Object?> || rows is! List<Object?>) {
      throw const FormatException('A table needs its table, columns and rows.');
    }
    return TableExport(
      table: table,
      columns: [for (final column in columns) _text(column)],
      rows: [for (final row in rows) _row(row)],
    );
  }

  /// This table as JSON.
  Map<String, Object?> toJson() => {
    'table': table,
    'columns': columns,
    'rows': [
      for (final row in rows) [for (final value in row) _encode(value)],
    ],
  };

  static String _text(Object? value) => switch (value) {
    final String text => text,
    _ => throw const FormatException('A column is not a text.'),
  };

  static List<Object?> _row(Object? value) => switch (value) {
    final List<Object?> row => [for (final item in row) _decode(item)],
    _ => throw const FormatException('A row is not a list.'),
  };

  static Object? _encode(Object? value) => switch (value) {
    final Uint8List bytes => {'blob': base64Encode(bytes)},
    final double number when !number.isFinite => {'real': '$number'},
    _ => value,
  };

  static Object? _decode(Object? value) => switch (value) {
    {'blob': final String text} => base64Decode(text),
    {'real': 'Infinity'} => double.infinity,
    {'real': '-Infinity'} => double.negativeInfinity,
    null || int() || double() || String() => value,
    _ => throw FormatException('$value is no value of a column.'),
  };
}
