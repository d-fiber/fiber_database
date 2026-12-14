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

import 'package:fiber_database/src/database/module/database_migration.dart';
import 'package:fiber_database/src/database/module/module_name.dart';

/// The part of the app database one package owns: its name and the
/// migrations that build its tables.
///
/// Use it in a package that writes its own SQL tables. `Database.open`
/// runs the migrations this module is missing, and each module has its own
/// version, so packages never touch each other's tables. Name the tables
/// with [ModuleName.table]. A package with `@Table` models gets a
/// generated module and does not write one.
///
/// ```dart
/// final class CartModule extends DatabaseModule {
///   const CartModule();
///
///   @override
///   ModuleName get name => ModuleName('cart');
///
///   @override
///   List<DatabaseMigration> get migrations => const [
///     DatabaseMigration.sql([
///       'CREATE TABLE cart_items (id INTEGER NOT NULL PRIMARY KEY, '
///           'name TEXT NOT NULL) STRICT',
///     ]),
///   ];
/// }
/// ```
abstract base class DatabaseModule {
  /// A module, for a subclass that gives its [name] and [migrations].
  const DatabaseModule();

  /// The name of this module, which starts the name of each of its tables.
  ///
  /// Never change it once shipped: the version of the module is stored
  /// under this name.
  ModuleName get name;

  /// The steps that build the tables of this module, in order.
  ///
  /// Never change or remove a shipped step: add a new one at the end.
  List<DatabaseMigration> get migrations;

  /// The version of this module, the number of its [migrations].
  int get version => migrations.length;
}
