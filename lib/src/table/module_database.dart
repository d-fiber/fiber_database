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

import 'package:fiber_database/src/database/clock/database_clock.dart';
import 'package:fiber_database/src/database/database.dart';
import 'package:fiber_database/src/database/key/database_key_store.dart';
import 'package:fiber_database/src/database/key/memory_key_store.dart';
import 'package:fiber_database/src/database/lease/database_lease.dart';
import 'package:fiber_database/src/database/module/database_module.dart';
import 'package:fiber_database/src/database/open/in_memory_database.dart'
    if (dart.library.io) 'package:fiber_database/src/database/open/in_memory_database_native.dart';
import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:fiber_database/src/table/change/transaction.dart';
import 'package:fiber_database/src/table/client/expired_rows.dart';
import 'package:fiber_database/src/table/read/placed_tree.dart';
import 'package:fiber_database/src/table/read/row_loader.dart';
import 'package:fiber_database/src/table/read/table_tree.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:fiber_database/src/table/transfer/module_export.dart';
import 'package:fiber_database/src/table/transfer/table_transfer.dart';
import 'package:fiber_database/src/table/transfer/transfer_problem.dart';
import 'package:fiber_database/src/table/transfer/transfer_result.dart';
import 'package:fiber_observable/fiber_observable.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The typed tables of one package: the base of the generated
/// `<Package>Tables`, which a package builds once, sets up with
/// [initialize] and keeps.
///
/// Building the tables reads nothing: [initialize] opens the database if
/// needed, brings the tables of the module up to date and takes its lease.
/// Every read and write returns at once after, without `await`: the
/// database is on the device, and a read by an index takes microseconds.
/// Before [initialize] completes, and once [dispose] is called, every query
/// throws a `NotInitializedError`.
///
/// ```dart
/// final db = NotesTables();
/// await db.initialize();
/// db.transaction(() {
///   db.notes.insert(const NoteDraft(text: 'Buy milk'));
///   db.tags.insert(const TagDraft(name: 'home'));
/// });
/// await db.dispose();
/// ```
abstract base class ModuleDatabase with Initializable {
  final DatabaseModule _module;
  DatabaseLease? _lease;

  /// The statements of the tables, freed when the lease is released.
  @internal
  late final StatementCache statements = StatementCache(() => database);

  /// The tables of a module, set up by [initialize].
  ModuleDatabase(this._module);

  /// The lease the tables read and write through.
  ///
  /// Throws a `NotInitializedError` before [initialize] completes and after
  /// [dispose].
  DatabaseLease get lease => _lease ?? (throw NotInitializedError(name: '$runtimeType'));

  /// The lease, or `null` before [initialize] and after [dispose], for the
  /// streams that end with it.
  @internal
  DatabaseLease? get currentLease => _lease;

  /// The open database, for a query the typed tables cannot write.
  ///
  /// Throws a `NotInitializedError` before [initialize] completes and after
  /// [dispose].
  CommonDatabase get database => lease.database;

  /// The time now, as the clock of the lease tells it: the clock of the
  /// system, or the one a test gave to [initialize].
  DateTime now() => lease.clock();

  /// Sets the tables up: opens the database if needed, brings the tables
  /// of the module up to date, takes the lease of the module, and deletes
  /// the rows that expired.
  ///
  /// Call it once, when the package starts, and await it before any read
  /// or write: [isInitialized] turns `true` once it completes. A call while
  /// it runs shares the same setup, and a call after it completed returns
  /// at once, its arguments ignored. When it throws, nothing is kept and a
  /// later call tries again. It throws what `Database.open` throws.
  ///
  /// ```dart
  /// final db = NotesTables();
  /// await db.initialize();
  /// db.isInitialized.value; // true
  /// ```
  ///
  /// The app calls it with no argument. The arguments are for the code
  /// that sets the tables up for others, such as the testing helpers of a
  /// package, a preview or a host that owns its database:
  ///
  /// - [isInMemory] sets the tables up on a new, empty database in memory,
  ///   for a test or a preview: no file and no key of the device is touched.
  /// - [database] is a database the host opened itself, used in place of
  ///   the encrypted file of the app.
  /// - [keys] is the key store of a host that keeps the key itself, in place
  ///   of the Keychain, the Keystore, DPAPI or libsecret.
  /// - [clock] is the time the tables read (`@CreatedAt`, `@UpdatedAt`,
  ///   expiry, trash), for a test that sets the time.
  ///
  /// ```dart
  /// final db = NotesTables();
  /// await db.initialize(isInMemory: true, clock: () => DateTime.utc(2026));
  /// ```
  Future<void> initialize({
    bool isInMemory = false,
    CommonDatabase? database,
    DatabaseKeyStore keys = const DatabaseKeyStore.secure(),
    DatabaseClock clock = systemClock,
  }) => initializing(() async {
    final lease = await Database.openModule(
      module: _module,
      database: isInMemory ? inMemoryDatabase() : database,
      keys: isInMemory ? MemoryKeyStore() : keys,
      clock: clock,
    );
    lease.whenReleased(statements.close);
    _lease = lease;
    try {
      for (final expired in expiredRows) {
        expired.purge();
      }
    } on Object {
      _lease = null;
      lease.release();
      rethrow;
    }
  });

  /// Releases the lease of these tables: they throw a `NotInitializedError`
  /// after, while the tables of the other packages keep working, and the
  /// streams of their queries end. Calling it twice, or before
  /// [initialize], does nothing; [initialize] sets them up again.
  ///
  /// ```dart
  /// await db.dispose();
  /// db.isInitialized.value; // false
  /// ```
  Future<void> dispose() {
    if (isInitialized.value) {
      _release();
    }
    return disposing(() async => _release());
  }

  /// Releases the lease at once, so that no read scheduled before the call
  /// runs on it.
  void _release() {
    final lease = _lease;
    _lease = null;
    lease?.release();
  }

  /// The rows that expire of every table of the module, written by the
  /// builder, which [initialize] purges.
  @protected
  List<ExpiredRows> get expiredRows => const [];

  /// The tables of the module, the tables of the lists included, written
  /// by the builder.
  @protected
  List<String> get tableNames => const [];

  /// The tables of the module, written by the builder, whose rules
  /// [importJson] checks.
  @protected
  List<NodeShape<Object>> get tableShapes => const [];

  /// Every row of every table of the module, with its version, ready to be
  /// saved as a backup and given back to [importJson].
  ///
  /// The backup is plain JSON, not encrypted: the app that saves it must
  /// keep it as safe as the data it holds.
  ///
  /// ```dart
  /// final backup = db.exportJson().encode();
  /// ```
  ModuleExport exportJson() => ModuleExport(
    module: '${lease.module.name}',
    version: lease.module.version,
    tables: tableNames.map((table) => exportTable(database: database, table: table)).toList(),
  );

  /// Replaces every row of the module with those of [data], and returns
  /// how many rows it wrote, or why it refused them.
  ///
  /// A backup of another module or of another version, a table or a column
  /// the module does not have, a row that breaks a rule of its table, or a
  /// value the tables cannot read back, such as the name of a value its
  /// enum does not have, is refused, and a refused import changes nothing.
  TransferResult importJson(ModuleExport data) {
    final module = '${lease.module.name}';
    if (data.module != module) {
      return TransferRejected(
        problem: TransferProblem.module,
        detail: 'the backup holds the module ${data.module}, not $module',
      );
    }
    if (data.version != lease.module.version) {
      return TransferRejected(
        problem: TransferProblem.version,
        detail:
            'the backup holds version ${data.version} of $module, and the '
            'tables are at version ${lease.module.version}',
      );
    }
    final known = tableNames.toSet();
    for (final table in data.tables) {
      if (!known.contains(table.table)) {
        return TransferRejected(
          problem: TransferProblem.table,
          detail: 'the module $module has no table ${table.table}',
        );
      }
    }
    final result = importTables(
      database: database,
      tables: data.tables,
      replace: known,
      rules: {
        for (final shape in tableShapes)
          if (shape case TableShape(:final rules) when rules.isNotEmpty) shape.name: rules,
      },
      readBack: () => tableShapes.forEach(_readEvery),
    );
    if (result is Transferred) {
      TableChanges.of(database).touched(known);
    }
    return result;
  }

  /// Reads every row of [shape], those of a soft delete and the expired
  /// ones included, as a query reads them, so that a value it cannot read
  /// throws.
  void _readEvery(NodeShape<Object> shape) {
    final tree = TableTree.of(shape: shape, alias: 't0');
    final statement = SqlStatement()..write('SELECT ');
    tree.writeColumns(statement);
    statement.write(' FROM ');
    tree.writeFrom(statement);
    final loader = RowLoader(statements: statements, skipped: const {});
    final rows = loader.select(statement);
    final loaded = loader.load(
      rows: rows,
      trees: [PlacedTree(tree: tree, base: 0)],
    );
    for (final row in rows) {
      shape.read(RowValues(row), 0, loaded);
    }
  }

  /// Runs [action] so that its writes are kept all together, or none of
  /// them when it throws, and returns what [action] returns.
  ///
  /// Use it when several writes only make sense together, such as moving a
  /// note to a new folder. The error [action] throws is thrown again. A
  /// transaction inside another one undoes only its own writes when it
  /// throws. The streams of the queries see the writes once the outermost
  /// transaction ends.
  ///
  /// [action] is synchronous, as every query is: an [action] that returns
  /// a `Future` is undone and throws a [DatabaseAsyncTransactionError].
  R transaction<R>(R Function() action) => runTransaction(database: database, action: action);
}
