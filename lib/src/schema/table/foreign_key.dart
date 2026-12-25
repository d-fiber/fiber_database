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

import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:meta/meta.dart';

/// The row of another table a column refers to: the column [column] of
/// [table], and what [onDelete] does when that row is deleted.
///
/// A write that names no existing row is refused.
@immutable
final class ForeignKey {
  /// The table referred to.
  final String table;

  /// The column of [table] referred to, its primary key.
  final String column;

  /// What happens to the row that refers when the row referred to is
  /// deleted.
  final OnChange onDelete;

  /// A reference to the column [column] of [table].
  const ForeignKey({required this.table, required this.column, this.onDelete = OnChange.noAction});

  /// This reference as the clause of a column.
  String get sql =>
      'REFERENCES ${sqlIdentifier.quote(table)} '
      '(${sqlIdentifier.quote(column)})${onDelete.clause('DELETE')}';

  @override
  bool operator ==(Object other) =>
      other is ForeignKey && other.table == table && other.column == column && other.onDelete == onDelete;

  @override
  int get hashCode => Object.hash(table, column, onDelete);
}
