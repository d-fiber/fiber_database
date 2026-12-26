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
import 'package:fiber_database/src/database/key/database_key.dart';
import 'package:fiber_database/src/database/key/database_key_store.dart';
import 'package:fiber_database/src/database/key/key_name.dart';
import 'package:fiber_database/src/database/lease/database_connection.dart';
import 'package:fiber_database/src/database/lease/database_lease.dart';
import 'package:fiber_database/src/database/module/database_module.dart';
import 'package:fiber_database/src/database/module/module_name.dart';
import 'package:fiber_database/src/database/module/module_versions.dart';
import 'package:fiber_database/src/database/open/open_database.dart'
    if (dart.library.io) 'package:fiber_database/src/database/open/open_database_native.dart'
    if (dart.library.js_interop) 'package:fiber_database/src/database/open/open_database_web.dart';
import 'package:fiber_database/src/database/recovery/database_recovery.dart';
import 'package:fiber_database/src/database/recovery/database_unreadable_exception.dart';
import 'package:fiber_database/src/devtools/database_inspector.dart';
import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:fiber_observable/fiber_observable.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The database of the app, encrypted on the device and shared by every
/// package that stores data.
///
/// Use it to give a package a place to store its data without managing a
/// file, a key or the encryption itself. Each package declares a
/// [DatabaseModule] and calls [open] when it starts: its tables are created
/// or upgraded, and it gets a [DatabaseLease]. It releases the lease when
/// it is disposed; the database closes when nobody holds one anymore.
///
/// A package with `@Table` models builds the generated `<Package>Tables`
/// and awaits its `initialize` instead, which does all of this for it.
///
/// ```dart
/// final lease = await Database.open(module: const CartModule());
/// lease.database.execute('INSERT INTO cart_items (name) VALUES (?)', [
///   'Coffee',
/// ]);
/// lease.release();
/// ```
extension type const Database._(Object _) {
  /// The name of the database file, in the support folder of the app.
  static const String fileName = 'app.sqlite';

  /// How long a write waits for a second connection to the file, opened by
  /// a background isolate, an app extension or a hot restart.
  static const Duration _busyTimeout = Duration(milliseconds: 2500);

  /// The pages SQLite keeps in memory, in KiB: twice its default, which
  /// makes a large import about a third faster once the tables outgrow
  /// the default.
  static const int _cacheKibibytes = 4096;
  static final ObservableBoolean _isInitialized = ObservableBoolean();
  static final ObservableObjectOrNull<DatabaseRecovery> _recovery = ObservableObjectOrNull();
  static DatabaseKeyStore? _keys;
  static DatabaseConnection? _openConnection;
  static Future<void>? _initializing;
  static int _pendingOpens = 0;

  /// The end of the last rotation asked for, so that each rotation starts
  /// once the one before it ended: two rotations at once would share the
  /// key stored aside, and one could delete the key of the other.
  static Future<void> _rotation = Future<void>.value();

  /// The key that encrypts the open file but that the key store refused to
  /// keep, until a later rotation stores it: it is also the key stored
  /// aside, which a new rotation must not replace before.
  static DatabaseKey? _unsavedKey;

  /// Whether the database is open.
  ///
  /// Use it to show or wait for the data of the app: it turns `true` when
  /// the database opens, and `false` when the last lease is released or the
  /// opening fails.
  ///
  /// ```dart
  /// Database.isInitialized.value;                 // false
  /// final lease = await Database.open(module: const CartModule());
  /// Database.isInitialized.value;                 // true
  /// Database.isInitialized.stream.listen(render); // true, then false
  /// lease.release();
  /// ```
  static final Observable<bool> isInitialized = _isInitialized.observable();

  /// The last time the database could not read its file and started over
  /// empty, since the app started; `null` when it never had to.
  ///
  /// This happens when the key is lost, such as after a restore on another
  /// device, or when the file is damaged. The old file is never deleted:
  /// it is moved aside next to the new one as `app.sqlite.unreadable-<time>`
  /// with its `-wal` and `-shm`, and the two most recent are kept. Listen
  /// to it to tell the user and your telemetry:
  ///
  /// ```dart
  /// Database.recovery.stream.listen((recovery) {
  ///   if (recovery != null) report('database reset: ${recovery.reason.name}');
  /// });
  /// await MyAppTables().initialize();
  /// ```
  ///
  /// A key store that fails for a moment is not a lost key: the key is read
  /// again a few times, and if it still fails [initialize] throws a
  /// [DatabaseKeyUnavailableError] and leaves the file as it is. Call it
  /// again later, such as when the app comes back to the foreground: the
  /// next call tries again.
  static final Observable<DatabaseRecovery?> recovery = _recovery.observable();

  static DatabaseConnection? get _connection => _openConnection;

  static set _connection(DatabaseConnection? connection) {
    _openConnection = connection;
    _isInitialized.value = connection != null;
  }

  /// Opens the database, if it is not open yet.
  ///
  /// Use it to open the database early, at app start, before any package
  /// needs it. A package that uses the database calls [open] instead, which
  /// also takes its lease. Calling it again while the database is opening
  /// or open does nothing more. When it throws, a later call tries again.
  ///
  /// Throws a [DatabaseNotEncryptedError] when the app is built without
  /// encryption support, and a [DatabaseKeyUnavailableError] when the
  /// system refuses the key.
  ///
  /// The file is left out of the backups of the device unless
  /// [isExcludedFromBackup] is false: its key never leaves the device, so a
  /// backup restored on another one could not be read anyway, and would
  /// only take space in the user's cloud. On Android it lives in the
  /// folder the system never backs up, and a file of an older version is
  /// moved there; on iOS and macOS its files are marked
  /// `isExcludedFromBackup`. The first call that opens the database
  /// decides.
  ///
  /// When the file cannot be read, it starts over empty and [recovery]
  /// tells why. Pass `isRecoveryAllowed: false` where no user is there to
  /// see it, such as in a job woken by the system right after a reboot,
  /// when the key store may not be ready yet: the file and the key are then
  /// left as they are, and it throws a [DatabaseUnreadableException]. The
  /// next call tries again, and the next launch of the app decides.
  ///
  /// ```dart
  /// try {
  ///   await Database.initialize(isRecoveryAllowed: false);
  /// } on DatabaseUnreadableException {
  ///   return tryAgainLater();
  /// }
  /// ```
  ///
  /// [database] and [keys] replace the file and the system key store in a
  /// test.
  static Future<void> initialize({
    bool isExcludedFromBackup = true,
    bool isRecoveryAllowed = true,
    @visibleForTesting CommonDatabase? database,
    @visibleForTesting DatabaseKeyStore keys = const DatabaseKeyStore.secure(),
  }) => _initializing ??= _initialize(
    database: database,
    keys: keys,
    isExcludedFromBackup: isExcludedFromBackup,
    isRecoveryAllowed: isRecoveryAllowed,
  ).catchError(_forgetFailedInitialization);

  /// Opens the database if needed, brings the tables of [module] up to
  /// date, and returns its lease.
  ///
  /// This is the call a package makes when it starts. Several packages can
  /// call it at the same time; each gets its own lease of the same
  /// database. It throws what [initialize] and [lease] throw.
  ///
  /// [database] and [keys] replace the file and the system key store in a
  /// test, and [clock] the time its tables read.
  ///
  /// ```dart
  /// final lease = await Database.open(module: const CartModule());
  /// lease.database.select('SELECT name FROM cart_items');
  /// lease.release();
  /// ```
  static Future<DatabaseLease> open({
    required DatabaseModule module,
    bool isExcludedFromBackup = true,
    bool isRecoveryAllowed = true,
    @visibleForTesting CommonDatabase? database,
    @visibleForTesting DatabaseKeyStore keys = const DatabaseKeyStore.secure(),
    @visibleForTesting DatabaseClock clock = systemClock,
  }) async {
    _pendingOpens++;
    try {
      await initialize(
        database: database,
        keys: keys,
        isExcludedFromBackup: isExcludedFromBackup,
        isRecoveryAllowed: isRecoveryAllowed,
      );
      _connection?.isClaimed = true;
      return lease(module, clock: clock);
    } finally {
      _pendingOpens--;
      _closeWhenUnused();
    }
  }

  /// A lease of [module], as [open] gives it, for the `initialize` of the
  /// typed tables, which takes the [database], [keys] and [clock] of a
  /// test.
  @internal
  static Future<DatabaseLease> openModule({
    required DatabaseModule module,
    CommonDatabase? database,
    DatabaseKeyStore keys = const DatabaseKeyStore.secure(),
    DatabaseClock clock = systemClock,
  }) => open(module: module, database: database, keys: keys, clock: clock);

  /// How many leases are held now.
  @visibleForTesting
  static int get leaseCount => _connection?.leases ?? 0;

  /// Closes the database and forgets it with every lease, so that the next
  /// test opens its own database, even when a lease of the last one was
  /// never released.
  ///
  /// A package that holds the database for as long as the app lives never
  /// releases its lease, and the database would stay open from one test to
  /// the next: the next [initialize] would do nothing, and the test would
  /// read the data of the one before. A lease taken before it throws a
  /// [NotInitializedError] when read, and releasing it does nothing.
  ///
  /// ```dart
  /// tearDown(Database.reset);
  /// ```
  @visibleForTesting
  static void reset() {
    final connection = _connection;
    _initializing = null;
    _keys = null;
    _unsavedKey = null;
    if (connection == null) return;
    _connection = null;
    connection.close();
    TableChanges.closeOf(connection.database);
    connection.database.close();
  }

  /// A lease of the open database for [module], once its tables are up to
  /// date.
  ///
  /// Prefer [open], which also opens the database. When a migration fails,
  /// none of the missing ones is kept and the data stays as it was.
  ///
  /// Throws a [NotInitializedError] while the database is not
  /// open, a [DatabaseMigrationError] when a migration throws, a
  /// [DatabaseDowngradeError] when the database holds a newer version of
  /// [module], and a [DatabaseTransactionOpenError] when a migration is due
  /// while a transaction is open.
  ///
  /// [clock] replaces the time the tables read, in a test.
  static DatabaseLease lease(DatabaseModule module, {@visibleForTesting DatabaseClock clock = systemClock}) {
    final connection = _connection ?? (throw NotInitializedError(name: 'Database'));
    ModuleVersions(connection.database).migrate(module);
    return DatabaseLease(module: module, connection: connection, clock: clock);
  }

  /// The version the open database holds of the module [name], 0 when it
  /// never ran a migration of it.
  ///
  /// Throws a [NotInitializedError] while the database is not
  /// open.
  static int versionOf(ModuleName name) {
    final connection = _connection ?? (throw NotInitializedError(name: 'Database'));
    return ModuleVersions(connection.database).versionOf(name);
  }

  static Future<void> _initialize({
    required CommonDatabase? database,
    required DatabaseKeyStore keys,
    required bool isExcludedFromBackup,
    required bool isRecoveryAllowed,
  }) async {
    final opened =
        database ??
        await openDatabase(
          name: fileName,
          keys: keys,
          isExcludedFromBackup: isExcludedFromBackup,
          isRecoveryAllowed: isRecoveryAllowed,
          lockTimeout: _busyTimeout,
          onRecovery: (recovery) => _recovery.value = recovery,
        );
    try {
      waitForLocks(database: opened, timeout: _busyTimeout);
      opened
        ..execute('PRAGMA foreign_keys = ON')
        ..execute('PRAGMA synchronous = NORMAL')
        ..execute('PRAGMA cache_size = -$_cacheKibibytes');
      ModuleVersions(opened).createTable();
    } on Object {
      opened.close();
      rethrow;
    }
    _keys = keys;
    _connection = DatabaseConnection(database: opened, onRelease: _closeWhenUnused);
    databaseInspector.register(() => _connection?.database);
  }

  /// Rebuilds the file without its empty pages, and returns how many bytes
  /// it gave back to the system.
  ///
  /// A delete frees its pages for the next writes, but the file keeps its
  /// size. Call this after a cleanup that deleted much of the data, such
  /// as a logout or a purge of old rows. It rewrites every page of the
  /// file, still encrypted, so run it on a loading screen, not while the
  /// user scrolls.
  ///
  /// ```dart
  /// db.notes.all.delete();
  /// final freed = Database.compact();
  /// ```
  ///
  /// Throws a [NotInitializedError] while the database is not
  /// open, and a [DatabaseBusyError] inside a transaction.
  static int compact() {
    final database = _openDatabase('compact');
    int bytes() => _pragma(database: database, name: 'page_count') * _pragma(database: database, name: 'page_size');
    final before = bytes();
    try {
      database.execute('VACUUM');
      if (_isWal(database)) {
        database.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      }
    } on SqliteException catch (error) {
      throw DatabaseBusyError(operation: 'compact', reason: error.message);
    }
    return before - bytes();
  }

  /// Encrypts the file with [key] in place of its current key, and keeps
  /// [key] in the key store.
  ///
  /// Use it to replace a key that may have leaked, or on a schedule your
  /// security policy sets. The data stays where it is; the open leases go
  /// on working. A rotation stopped half way, by a crash or a key store
  /// that fails, never loses the data: the new key is stored aside first,
  /// and the next open uses whichever key reads the file. Rotations asked
  /// for at the same time run one after the other, in the order they were
  /// asked for.
  ///
  /// ```dart
  /// await Database.rotateKey(DatabaseKey.generate());
  /// ```
  ///
  /// Throws a [NotInitializedError] while the database is not
  /// open, a [DatabaseBusyError] inside a transaction or while another
  /// connection, such as a background isolate, holds the file, and a
  /// [DatabaseKeyUnavailableError] when the key store refuses the key.
  static Future<void> rotateKey(DatabaseKey key) {
    final rotation = _rotation.then((_) => _rotate(key));
    _rotation = rotation.catchError((_) {});
    return rotation;
  }

  static Future<void> _rotate(DatabaseKey key) async {
    _openDatabase('rotateKey');
    final keys = _keys ?? const DatabaseKeyStore.secure();
    final next = keys.named(KeyName.nextDatabase);
    if (_unsavedKey case final unsaved?) {
      await _keep(() => keys.save(unsaved));
      _unsavedKey = null;
    }
    await _keep(() => next.save(key));
    final database = _openDatabase('rotateKey');
    final isWal = _isWal(database);
    try {
      if (isWal) {
        database.execute('PRAGMA wal_checkpoint(TRUNCATE)');
        final mode = database.select('PRAGMA journal_mode = DELETE').rows.single.single;
        if (mode != 'delete') {
          throw DatabaseBusyError(operation: 'rotateKey', reason: 'another connection holds the file');
        }
      }
      database.execute("PRAGMA hexrekey = '${key.hex}'");
    } on SqliteException catch (error) {
      throw DatabaseBusyError(operation: 'rotateKey', reason: error.message);
    } finally {
      if (isWal) database.execute('PRAGMA journal_mode = WAL');
    }
    _unsavedKey = key;
    await _keep(() => keys.save(key));
    _unsavedKey = null;
    await _keep(next.delete);
  }

  static Future<void> _keep(Future<void> Function() write) async {
    try {
      await write();
    } on Object catch (error) {
      throw DatabaseKeyUnavailableError(error);
    }
  }

  /// The open database, outside any transaction, for [operation].
  static CommonDatabase _openDatabase(String operation) {
    final database = (_connection ?? (throw NotInitializedError(name: 'Database'))).database;
    if (!database.autocommit) {
      throw DatabaseBusyError(operation: operation, reason: 'a transaction is open');
    }
    return database;
  }

  static int _pragma({required CommonDatabase database, required String name}) =>
      database.select('PRAGMA $name').rows.single.single! as int;

  static bool _isWal(CommonDatabase database) =>
      '${database.select('PRAGMA journal_mode').rows.single.single}'.toLowerCase() == 'wal';

  static Never _forgetFailedInitialization(Object error, StackTrace stackTrace) {
    _initializing = null;
    Error.throwWithStackTrace(error, stackTrace);
  }

  /// Closes the database once no lease holds it and no [open] waits; one
  /// opened by [initialize] alone stays open until its first lease.
  static void _closeWhenUnused() {
    final connection = _connection;
    if (connection == null || _pendingOpens > 0 || !connection.isUnused) return;
    _connection = null;
    _initializing = null;
    _unsavedKey = null;
    TableChanges.closeOf(connection.database);
    connection.database.close();
  }
}
