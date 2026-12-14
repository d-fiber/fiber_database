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

import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:meta/meta_meta.dart';

/// Marks a field that points to a row of another table, and says what
/// happens to this row when that row is deleted.
///
/// Use it on a field that holds a key, naming the model of the other
/// table, so a key that points to no row is refused:
///
/// ```dart
/// @References(table: Folder, onDelete: OnChange.cascade)
/// final FolderId? parentId;
/// ```
///
/// On a related row (`final Author author`) or a `Ref<Folder>`, the type
/// already names the table: leave [table] out and set only [onDelete] to
/// override the `onDelete` of the other model's `@Table`:
///
/// ```dart
/// @References(onDelete: OnChange.setNull)
/// final Author? coauthor;
/// ```
///
/// By default, deleting a row that others point to is refused.
@Target({TargetKind.field})
final class References {
  /// The model of the other table, `null` when the field's type names it.
  final Type? table;

  /// What happens to this row when the row it points to is deleted.
  final OnChange onDelete;

  /// A reference to a row of [table], or of the model the field's type
  /// names when [table] is `null`.
  const References({this.table, this.onDelete = OnChange.noAction});
}
