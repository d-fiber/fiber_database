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

import 'package:flutter/foundation.dart';

/// A page of the rows of a table, as the inspector of the app answers it:
/// each value as text.
@immutable
final class RowsPage {
  /// The table.
  final String table;

  /// How many rows it holds.
  final int total;

  /// The index of the first row of the page.
  final int offset;

  /// Its columns.
  final List<String> columns;

  /// The rows of the page, each value as text.
  final List<List<String>> rows;

  /// The rows [rows] of [table] from [offset], out of [total].
  const RowsPage({
    required this.table,
    required this.total,
    required this.offset,
    required this.columns,
    required this.rows,
  });

  /// The page read from [json], the answer of `ext.database.rows`.
  factory RowsPage.fromJson(Map<String, Object?> json) => RowsPage(
    table: json['table']! as String,
    total: json['total']! as int,
    offset: json['offset']! as int,
    columns: (json['columns']! as List<Object?>).map((column) => column! as String).toList(),
    rows: (json['rows']! as List<Object?>)
        .map((row) => (row! as List<Object?>).map((value) => '${value ?? 'null'}').toList())
        .toList(),
  );
}
