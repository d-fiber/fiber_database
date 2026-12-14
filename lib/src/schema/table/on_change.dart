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

/// What happens to the rows that point to a row when that row is deleted.
///
/// ```dart
/// @References(table: Folder, onDelete: OnChange.cascade)
/// final FolderId? parentId;
/// ```
enum OnChange {
  /// The delete is refused while a row points to it, checked at once.
  restrict('RESTRICT'),

  /// The rows that point to it are deleted with it.
  cascade('CASCADE'),

  /// The rows that point to it are kept, with that field set to null.
  setNull('SET NULL'),

  /// The delete is refused while a row points to it, checked at the end of
  /// the statement: the default.
  noAction('NO ACTION');

  /// This action as SQL.
  final String sql;

  const OnChange(this.sql);

  /// The clause of this action for [event], such as `DELETE`, empty for
  /// [noAction], the default.
  String clause(String event) => this == noAction ? '' : ' ON $event $sql';
}
