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

import 'package:sqlite3/common.dart';

/// A change of the database written in Dart, for [DatabaseMigration.code].
typedef DatabaseChange = void Function(CommonDatabase database);

/// One step that moves the tables of a module to the next version.
///
/// A `DatabaseModule` lists its steps in order; to change the tables, add a
/// step at the end. Never change or remove a shipped step: devices that
/// already ran it would not run it again, and their tables would differ
/// from a fresh install.
///
/// ```dart
/// static final List<DatabaseMigration> migrations = [
///   DatabaseMigration.sql([
///     'CREATE TABLE cart_items (id INTEGER NOT NULL PRIMARY KEY, '
///         'name TEXT NOT NULL) STRICT',
///   ]),
///   DatabaseMigration.code(_splitNames),
/// ];
/// ```
sealed class DatabaseMigration {
  const DatabaseMigration();

  /// A step that runs the SQL [statements] in order, the usual way to
  /// create or change tables and indexes.
  const factory DatabaseMigration.sql(List<String> statements) = SqlMigration;

  /// A step that runs [apply], for a change that needs Dart, such as
  /// rewriting the JSON of each row.
  const factory DatabaseMigration.code(DatabaseChange apply) = CodeMigration;

  /// A step that runs [step], then [seeds] once every missing step of the
  /// module ran, for the generated tables: the seeds insert rows of the
  /// models of the last version, whose columns the steps after [step] may
  /// add or rename.
  ///
  /// A database several versions behind runs [step] in its place, the
  /// steps after it, then [seeds]; a module written by hand rarely needs
  /// it.
  const factory DatabaseMigration.seeded({required DatabaseMigration step, required DatabaseChange seeds}) =
      SeededMigration;

  /// Runs this step on [database].
  ///
  /// The step already runs inside a transaction: it never begins or ends
  /// one itself.
  void applyTo(CommonDatabase database);
}

/// A step made of SQL statements, run in order.
final class SqlMigration extends DatabaseMigration {
  /// The statements of this step, one statement each.
  final List<String> statements;

  /// The step that runs [statements].
  const SqlMigration(this.statements);

  @override
  void applyTo(CommonDatabase database) => statements.forEach(database.execute);
}

/// A step written in Dart.
final class CodeMigration extends DatabaseMigration {
  /// What this step does to the database.
  final DatabaseChange apply;

  /// The step that runs [apply].
  const CodeMigration(this.apply);

  @override
  void applyTo(CommonDatabase database) => apply(database);
}

/// A step whose rows are inserted once the last missing step ran.
final class SeededMigration extends DatabaseMigration {
  /// The change of the tables of this version.
  final DatabaseMigration step;

  /// What inserts the rows of this version, in the tables of the last one.
  final DatabaseChange seeds;

  /// The step that runs [step], then [seeds] after the last step.
  const SeededMigration({required this.step, required this.seeds});

  /// Runs [step], then [seeds] at once: the migration of a module runs
  /// [seeds] after its last step instead.
  @override
  void applyTo(CommonDatabase database) {
    step.applyTo(database);
    seeds(database);
  }
}
