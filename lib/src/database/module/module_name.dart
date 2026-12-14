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

import 'package:fiber_database/src/database/module/raw_module_name.dart';
import 'package:fiber_database/src/error/database_setup_error.dart';

/// The name of a module: lowercase letters, digits and underscores,
/// starting with a letter, such as `log` or `analytika`.
///
/// Prefixing every table with the module name keeps two packages from
/// writing to the same table: [table] builds those names.
///
/// ```dart
/// final name = ModuleName('logan');
/// name.table('runs'); // 'logan_runs'
/// ```
extension type const ModuleName._(String value) implements RawModuleName {
  static final RegExp _pattern = RegExp(r'^[a-z][a-z0-9_]*$');

  /// The name reserved by the database itself, which no module may take.
  static const String reserved = RawModuleName.reserved;

  /// The module name [value].
  ///
  /// Throws a [DatabaseInvalidModuleNameError] when [value] is not
  /// lowercase letters, digits and underscores starting with a letter, is
  /// [reserved], or is `sqlite` or starts with `sqlite_`: SQLite keeps the
  /// tables whose name starts with `sqlite_` for itself, so such a module
  /// could never create one.
  factory ModuleName(String value) {
    if (!_pattern.hasMatch(value) || value == reserved || value == 'sqlite' || value.startsWith('sqlite_')) {
      throw DatabaseInvalidModuleNameError(value);
    }
    return ModuleName._(value);
  }

  /// The name of the table [suffix] of this module.
  String table(String suffix) => '${value}_$suffix';
}
