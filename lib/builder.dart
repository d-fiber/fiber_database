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

/// The builder of `database`, which writes the tables, the typed
/// queries and the migrations of the `@Table` models of a package.
library;

import 'package:build/build.dart';
import 'package:fiber_database/src/builder/module/table_modules.dart';
import 'package:fiber_database/src/builder/tables_builder.dart';

/// Writes `lib/gen/database/tables.g.dart` with the tables of every
/// `@Table` model of the package, and appends each new version of its
/// tables to `lib/gen/database/schema.g.dart`.
///
/// The option `module` names the module of the tables, the package by
/// default: a package renamed after its tables shipped keeps its module
/// with it. The option `modules` splits the package into several modules,
/// each one writing `lib/gen/database/<module>.tables.g.dart` and
/// `lib/gen/database/<module>.schema.g.dart`.
///
/// The option `allow_drop_tables: true` lets a build drop the tables of
/// the models removed from the package, with their rows, in its next
/// version, rather than stop: data loss is never implicit. Remove it once
/// that version is recorded.
Builder tablesBuilder(BuilderOptions options) => TablesBuilder(
  modules: TableModules.fromOptions(options.config),
  isDropTablesAllowed: options.config['allow_drop_tables'] as bool? ?? false,
);
