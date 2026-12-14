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

/// The rule of a table a write would break, as a `Rejected` write reports
/// it.
///
/// ```dart
/// if (result case Rejected(conflict: WriteConflict.unique)) {
///   showEmailTaken();
/// }
/// ```
enum WriteConflict {
  /// Another row already holds the same value in a `@Unique` column.
  unique('another row already holds this value in a unique column'),

  /// Another row already holds the same primary key.
  primaryKey('another row already holds this key'),

  /// A related row, an item of a list or a `@References` column names a
  /// row that is not stored, or the row deleted is still related to.
  foreignKey(
    'a related row is not stored, insert it first, or the row deleted is '
    'still related to another one',
  ),

  /// A required column received null, such as a `double` that is NaN,
  /// which is stored as null.
  notNull('a required column received null'),

  /// A value breaks a rule of its field, `@TextLength`, `@Range` or
  /// `@Matches`: the `Rejected` holds the field and the rule.
  invalid('a value breaks a rule of its field'),

  /// The model holds an older `@Version` than the row stored: another write
  /// came in between, read the row again.
  stale('another write changed the row since it was read'),

  /// No row has the key of the model written: it was deleted, put in the
  /// trash, expired, or never stored. Insert it, or read it again.
  missing('no row has this key: it was deleted or never stored'),

  /// Another rule of the table refused the write.
  other('another rule of the table refused the write');

  /// What the conflict means, in a sentence.
  final String description;

  const WriteConflict(this.description);

  /// The conflict of the error code [code] of the database, `null` when
  /// [code] breaks no rule.
  static WriteConflict? ofCode(int code) => switch (code) {
    2067 => unique,
    1555 || 2579 => primaryKey,
    787 => foreignKey,
    1299 => notNull,
    _ when code & 0xff == 19 => other,
    _ => null,
  };
}
