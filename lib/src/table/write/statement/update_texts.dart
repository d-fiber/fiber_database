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

import 'package:fiber_database/src/table/write/statement/update_columns.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// The texts of the updates of a table, one per set of columns, written
/// once by [write].
///
/// A counter updated at each tap finds its text by a hash of its columns,
/// with no string built.
@internal
final class UpdateTexts<U extends Updates<U>> {
  /// Writes the text of the statement of an update of these columns.
  final String Function(UpdateColumns columns) write;
  final Map<int, List<_UpdateText>> _byHash = {};

  /// The texts [write] writes for a set of columns.
  UpdateTexts(this.write);

  /// The text of the statement of [updates].
  String of(U updates) {
    final bucket = _byHash[UpdateColumns.hashOf(updates)] ??= [];
    for (final text in bucket) {
      if (text.columns.matches(updates)) return text.sql;
    }
    final columns = UpdateColumns.of(updates);
    final sql = write(columns);
    bucket.add(_UpdateText(columns: columns, sql: sql));
    return sql;
  }
}

/// The text [sql] of an update of [columns].
final class _UpdateText {
  final UpdateColumns columns;
  final String sql;

  const _UpdateText({required this.columns, required this.sql});
}
