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

import 'package:meta/meta_meta.dart';

/// Marks a function that moves the tables to [version] by hand.
///
/// Use it for a change the builder refuses to guess, such as a removed
/// column or a type that changed. The function is a public top-level
/// function of the package; it receives the database and runs the
/// statements that turn the tables of `version - 1` into the current
/// models. It runs inside the migration, so a failure leaves the data as it
/// was. Once a version with it has shipped, keep the function as it is.
///
/// ```dart
/// @MigrationStep(3)
/// void renameTitle(CommonDatabase database) => database.execute(
///   'ALTER TABLE my_app_notes RENAME COLUMN title TO text',
/// );
/// ```
@Target({TargetKind.function})
final class MigrationStep {
  /// The version this step moves the tables to, 2 or more.
  final int version;

  /// Moves the tables to [version].
  const MigrationStep(this.version);
}
