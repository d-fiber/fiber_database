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
import 'package:fiber_database/src/database/module/database_module.dart';
import 'package:fiber_database/src/database/module/module_name.dart';
import 'package:fiber_database/src/database/module/raw_module_name.dart';
import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The stored version of each module, and the run of its missing
/// migrations.
@internal
final class ModuleVersions {
  /// The table of the versions, one row per module that ran a migration.
  static const String table = 'app_database_modules';
  final CommonDatabase _database;

  /// The versions kept in [_database].
  const ModuleVersions(this._database);

  /// Creates [table] when the database does not have it yet.
  void createTable() => _database.execute(
    'CREATE TABLE IF NOT EXISTS $table (name TEXT NOT NULL PRIMARY KEY, '
    'version INTEGER NOT NULL) STRICT',
  );

  /// The version the database holds of the module [name], 0 when it never
  /// ran a migration of it.
  int versionOf(ModuleName name) {
    final rows = _database.select('SELECT version FROM $table WHERE name = ?', [name.value]);
    return rows.isEmpty ? 0 : rows.first['version'] as int;
  }

  /// Runs the migrations [module] is missing, all or none, and stores its
  /// new version.
  ///
  /// The steps run with the foreign keys off, as SQLite advises for a change
  /// of schema, and every reference is checked after the last one. The
  /// seeds of the steps run after the last step, in the tables of the last
  /// version, which their drafts describe.
  ///
  /// Throws a [DatabaseMigrationError] when a step fails or ends the
  /// transaction itself, a [DatabaseDowngradeError] when the database holds
  /// a newer version, a [DatabaseTransactionOpenError] when a transaction
  /// is already open, and a [DatabaseOverlappingModuleError] when a new
  /// module overlaps one the database holds.
  void migrate(DatabaseModule module) {
    final name = module.name;
    final migrations = module.migrations;
    final from = versionOf(name);
    final to = migrations.length;
    if (from == to) return;
    if (from == 0) _checkOverlaps(name);
    if (from > to) {
      throw DatabaseDowngradeError(module: name, stored: from, known: to);
    }
    if (!_database.autocommit) {
      throw DatabaseTransactionOpenError(name);
    }
    final isForeignKeysOn = _database.select('PRAGMA foreign_keys').single.values.first == 1;
    if (isForeignKeysOn) _database.execute('PRAGMA foreign_keys = OFF');
    try {
      _database.execute('BEGIN IMMEDIATE');
      _runSteps(name: name, migrations: migrations, from: from, isForeignKeysOn: isForeignKeysOn);
    } finally {
      if (isForeignKeysOn) _database.execute('PRAGMA foreign_keys = ON');
    }
  }

  /// Runs the [migrations] of the module [name] it is missing since the
  /// version [from] in the transaction [migrate] just began, then commits
  /// it, or rolls it back when a step fails.
  void _runSteps({
    required ModuleName name,
    required List<DatabaseMigration> migrations,
    required int from,
    required bool isForeignKeysOn,
  }) {
    final to = migrations.length;
    var version = from;
    final seeds = <int, DatabaseChange>{};
    int? seeding;
    try {
      // Another connection, such as a background isolate, may have run some
      // of the steps while this one waited for the lock.
      version = versionOf(name);
      if (version > to) {
        throw DatabaseDowngradeError(module: name, stored: version, known: to);
      }
      while (version < to) {
        switch (migrations[version]) {
          case SeededMigration(:final step, seeds: final seed):
            step.applyTo(_database);
            seeds[version + 1] = seed;
          case final migration:
            migration.applyTo(_database);
        }
        if (_database.autocommit) {
          throw _StepEndedTransaction();
        }
        version++;
      }
      for (final MapEntry(key: seeded, value: seed) in seeds.entries) {
        seeding = seeded;
        seed(_database);
        if (_database.autocommit) {
          throw _StepEndedTransaction();
        }
      }
      if (isForeignKeysOn) _checkForeignKeys(name);
      _database
        ..execute(
          'INSERT INTO $table (name, version) VALUES (?, ?) '
          'ON CONFLICT (name) DO UPDATE SET version = excluded.version',
          [name.value, to],
        )
        ..execute('COMMIT');
    } on Object catch (error, stackTrace) {
      if (!_database.autocommit) {
        _database.execute('ROLLBACK');
      }
      Error.throwWithStackTrace(
        DatabaseMigrationError(module: name, version: seeding ?? (version < to ? version + 1 : to), cause: error),
        stackTrace,
      );
    }
  }

  /// Throws a [DatabaseOverlappingModuleError] when the name of [module],
  /// migrated for the first time, starts the name of a module the database
  /// already holds, or the reverse, followed by `_`, or starts the name the
  /// database keeps for itself.
  ///
  /// Only a new module is checked: the modules of a database already in
  /// use keep opening as they did.
  void _checkOverlaps(ModuleName module) {
    final value = module.value;
    final others = [
      RawModuleName.reserved,
      for (final row in _database.select('SELECT name FROM $table')) row['name'] as String,
    ];
    for (final other in others) {
      if (other == value) continue;
      if (other.startsWith('${value}_') || value.startsWith('${other}_')) {
        throw DatabaseOverlappingModuleError(module: module, other: other);
      }
    }
  }

  /// Throws a [_BrokenReference] when a row of a table of the module
  /// [module], or of a table that refers to one of them, refers to a row
  /// that does not exist, which the steps, run with the foreign keys off,
  /// may have left.
  ///
  /// The steps run with the foreign keys off so that a table copied into a
  /// new one, then dropped, as a change of its key needs, neither deletes
  /// the rows that refer to it through a cascade, nor fails: the references
  /// are checked once, after the last step. Only the tables the module may
  /// have changed are checked, those named after it and those that refer
  /// to them, so that a migration does not read every table of the app.
  void _checkForeignKeys(ModuleName module) {
    final prefix = '${module.value}_';
    final tables = _database
        .select(
          "SELECT m.name AS name FROM sqlite_master AS m WHERE m.type = 'table' "
          'AND (substr(m.name, 1, length(?1)) = ?1 OR EXISTS (SELECT 1 FROM '
          'pragma_foreign_key_list(m.name) AS f WHERE substr(f."table", 1, '
          'length(?1)) = ?1))',
          [prefix],
        )
        .map((row) => row['name'] as String)
        .toSet();
    for (final table in tables) {
      final broken = _database.select('SELECT parent FROM pragma_foreign_key_check(?) LIMIT 1', [table]);
      if (broken.isNotEmpty) {
        throw _BrokenReference(table: table, parent: broken.single['parent'] as String);
      }
    }
  }
}

/// The cause of a [DatabaseMigrationError] whose steps left rows that
/// refer to rows that do not exist.
final class _BrokenReference extends Error {
  final String table;
  final String parent;

  _BrokenReference({required this.table, required this.parent});

  @override
  String toString() =>
      'the steps left rows referring to rows that do not exist, such as a '
      'row of $table referring to $parent: delete or fix those '
      'rows in a step, since the steps run with the foreign keys off and '
      'no cascade deletes them';
}

/// The cause of a [DatabaseMigrationError] whose step committed or
/// rolled back the transaction of the migration.
final class _StepEndedTransaction extends Error {
  _StepEndedTransaction();

  @override
  String toString() =>
      'the step ended the transaction of the migration, which a step never '
      'does';
}
