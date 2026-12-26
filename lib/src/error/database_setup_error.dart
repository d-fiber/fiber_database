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
import 'package:fiber_database/src/table/write/result/field_name.dart';
import 'package:fiber_database/src/table/write/result/violation.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';

/// A mistake in how the app uses the database, with a message that says
/// how to fix it.
///
/// It is an [Error], not an exception: the code must change, no screen
/// can recover from it. Catch it at startup to show the message to the
/// developer:
///
/// ```dart
/// try {
///   await Database.initialize();
/// } on DatabaseSetupError catch (error) {
///   runApp(SetupErrorApp(name: error.name, message: error.message));
/// }
/// ```
sealed class DatabaseSetupError extends Error {
  /// The name of the error, as its class is named.
  final String name;

  /// What went wrong, and how to fix it.
  final String message;

  /// An error named [name], which tells the developer what went wrong and
  /// how to fix it in [message].
  DatabaseSetupError({required this.name, required this.message});

  @override
  String toString() => '$name: $message';
}

/// A module was given a name that cannot prefix its tables.
final class DatabaseInvalidModuleNameError extends DatabaseSetupError {
  /// The name refused.
  final String value;

  /// The error of the module name [value].
  DatabaseInvalidModuleNameError(this.value)
    : super(
        name: 'DatabaseInvalidModuleNameError',
        message:
            'The module name "$value" is refused. A module name is lowercase '
            'letters, digits and underscores, starting with a letter, and '
            'is not ${RawModuleName.reserved}, sqlite, or a name starting '
            'with sqlite_, which SQLite keeps for its own tables.',
      );
}

/// A lease was asked before `Database.initialize()` completed, or after
/// the last lease closed the database.
final class DatabaseNotInitializedError extends DatabaseSetupError {
  /// The error of a lease asked while the database is closed.
  DatabaseNotInitializedError()
    : super(
        name: 'DatabaseNotInitializedError',
        message:
            'The database of the app is not open: take the lease with '
            'Database.open(), or await Database.initialize() right '
            'before Database.lease().',
      );
}

/// The app is built without encryption support, so the database would be
/// readable outside of it.
final class DatabaseNotEncryptedError extends DatabaseSetupError {
  /// The error of an app built without encryption support.
  DatabaseNotEncryptedError()
    : super(
        name: 'DatabaseNotEncryptedError',
        message:
            'The SQLite of this app cannot encrypt its database. Add this to '
            'the pubspec.yaml of the app, then rebuild it:\n'
            '\n'
            'hooks:\n'
            '  user_defines:\n'
            '    sqlite3:\n'
            '      source: sqlite3mc\n',
      );
}

/// The secure storage of the system could not keep the key of the
/// database.
final class DatabaseKeyUnavailableError extends DatabaseSetupError {
  /// What the secure storage threw.
  final Object cause;

  /// The error of a secure storage that refused the key, for [cause].
  DatabaseKeyUnavailableError(this.cause)
    : super(
        name: 'DatabaseKeyUnavailableError',
        message:
            'The secure storage refused the key of the database ($cause). On '
            'Linux, install libsecret and run a keyring.',
      );
}

/// A migration of a module threw; the tables of that module were left as
/// they were.
final class DatabaseMigrationError extends DatabaseSetupError {
  /// The module whose migration threw.
  final RawModuleName module;

  /// The version the failed migration brings the module to, from 1.
  final int version;

  /// What the migration threw.
  final Object cause;

  /// The error of the migration of [module] to [version], for [cause].
  DatabaseMigrationError({required this.module, required this.version, required this.cause})
    : super(
        name: 'DatabaseMigrationError',
        message:
            'The migration of the module ${module.value} to version $version '
            'failed ($cause). Fix that migration: none of the missing '
            'migrations of this module was kept.',
      );
}

/// A module took a lease while a transaction was open, so its missing
/// migrations could not run.
///
/// The open transaction is left untouched.
final class DatabaseTransactionOpenError extends DatabaseSetupError {
  /// The module whose lease was refused.
  final RawModuleName module;

  /// The error of a lease of [module] taken inside a transaction.
  DatabaseTransactionOpenError(this.module)
    : super(
        name: 'DatabaseTransactionOpenError',
        message:
            'The module ${module.value} took a lease while a transaction of the '
            'database was open, so its migrations could not run. Take the '
            'lease before BEGIN, or after COMMIT or ROLLBACK.',
      );
}

/// The database holds a newer version of a module than this build knows,
/// most often after an older build was installed over a newer one.
final class DatabaseDowngradeError extends DatabaseSetupError {
  /// The module kept at a newer version.
  final RawModuleName module;

  /// The version the database holds.
  final int stored;

  /// The version of the module in this build of the app.
  final int known;

  /// The error of [module] kept at [stored] while the app knows [known].
  DatabaseDowngradeError({required this.module, required this.stored, required this.known})
    : super(
        name: 'DatabaseDowngradeError',
        message:
            'The database holds the module ${module.value} at version '
            '$stored, but this build only knows version $known. A module '
            'never removes a migration: install the newer build again.',
      );
}

/// A lease was read after it was released.
final class DatabaseLeaseReleasedError extends DatabaseSetupError {
  /// The module of the released lease.
  final RawModuleName module;

  /// The error of a lease of [module] read after its release.
  DatabaseLeaseReleasedError(this.module)
    : super(
        name: 'DatabaseLeaseReleasedError',
        message:
            'The lease of the module ${module.value} was released: take a new '
            'one with Database.lease().',
      );
}

/// A `where`, `any` or `not` with no condition, which would otherwise
/// match every row.
final class DatabaseEmptyFilterError extends DatabaseSetupError {
  /// The error of a filter that wrote no condition.
  DatabaseEmptyFilterError()
    : super(
        name: 'DatabaseEmptyFilterError',
        message:
            'A where, any or not wrote no condition, so it would stand for every '
            'row: write at least one condition, such as '
            '(o) => o.id.eq(id), or read every row with all.',
      );
}

/// An `update` of a query whose function set no column.
final class DatabaseEmptyUpdateError extends DatabaseSetupError {
  /// The table of the update.
  final String table;

  /// The error of an update of [table] that set nothing.
  DatabaseEmptyUpdateError(this.table)
    : super(
        name: 'DatabaseEmptyUpdateError',
        message:
            'An update of $table set no column: set at least one, such as '
            "(o) => o.text('Buy milk').",
      );
}

/// A `transaction()` given an async action, whose writes after an `await`
/// would run outside the transaction.
final class DatabaseAsyncTransactionError extends DatabaseSetupError {
  /// The error of an asynchronous action given to a transaction.
  DatabaseAsyncTransactionError()
    : super(
        name: 'DatabaseAsyncTransactionError',
        message:
            'The action of transaction() answered a Future, so its writes after '
            'an await would run outside the transaction: nothing was kept. '
            'Every query is synchronous, so await what you need before the '
            'transaction and keep its action synchronous.',
      );
}

/// A row holds the name of an enum value that the enum no longer has.
final class DatabaseUnknownValueError extends DatabaseSetupError {
  /// The name stored in the row.
  final String value;

  /// The names of the values of the enum now.
  final List<String> choices;

  /// The error of the stored name [value], which none of [choices] has.
  DatabaseUnknownValueError({required this.value, required List<Enum> choices})
    : choices = [for (final choice in choices) choice.name],
      super(
        name: 'DatabaseUnknownValueError',
        message:
            'A row holds "$value", which is no value of its enum anymore '
            '(${[for (final choice in choices) choice.name].join(', ')}). A '
            'value removed from an enum stays in the rows already stored: '
            'keep it, or write a migration step that changes those rows.',
      );
}

/// A query read with `one()` matched several rows.
final class DatabaseManyRowsError extends DatabaseSetupError {
  /// The table of the query.
  final String table;

  /// The error of a query of [table] that matched several rows.
  DatabaseManyRowsError(this.table)
    : super(
        name: 'DatabaseManyRowsError',
        message:
            'one() found several rows of $table, so its condition does not name '
            'one row: name it by a unique column, or read the rows with get() '
            'or the first one with first().',
      );
}

/// A sum of an `int` column went past the largest `int`.
final class DatabaseSumOverflowError extends DatabaseSetupError {
  /// The table of the sum.
  final String table;

  /// The error of a sum of [table] past the largest `int`.
  DatabaseSumOverflowError(this.table)
    : super(
        name: 'DatabaseSumOverflowError',
        message:
            'A sum of $table went past the largest int, 9223372036854775807, '
            'so it has no exact answer: sum fewer rows, or a double column.',
      );
}

/// A write read with `orThrow()` was rejected by a rule of its table.
final class DatabaseWriteRejectedError extends DatabaseSetupError {
  /// The field and the rule it breaks, or `null`.
  final Violation? violation;

  /// The table written to.
  final String table;

  /// The rule the write would break.
  final WriteConflict conflict;

  /// The fields that caused it, when known.
  final List<FieldName> fields;

  /// The error of a write on [table] rejected for [conflict], and the
  /// [violation] of a rule of a field for `WriteConflict.invalid`.
  DatabaseWriteRejectedError({required this.table, required this.conflict, this.violation, this.fields = const []})
    : super(
        name: 'DatabaseWriteRejectedError',
        message:
            'A write on $table was rejected (${conflict.name}: '
            '${violation ?? conflict.description}'
            '${violation == null && fields.isNotEmpty ? ' (${fields.join(', ')})' : ''}'
            ') and read with orThrow(). '
            'When a rule of the table can refuse the write, read the result '
            'with a switch on Written and Rejected instead.',
      );
}

/// A `unique(...)` picked fields that are not unique together, so its write
/// could not tell which row it replaces.
final class DatabaseNotUniqueError extends DatabaseSetupError {
  /// The table written to.
  final String table;

  /// The columns named.
  final List<String> columns;

  /// The error of the columns [columns] of [table].
  DatabaseNotUniqueError({required this.table, required this.columns})
    : super(
        name: 'DatabaseNotUniqueError',
        message:
            'unique on $table picks ${columns.join(', ')}, which no unique '
            'index of the table covers: mark the field @Unique(), or add '
            'the group to @Table(unique: [...]), so that two rows never '
            'share these values.',
      );
}

/// The app is built without full-text search, which a `@Searchable` table
/// needs.
final class DatabaseSearchUnavailableError extends DatabaseSetupError {
  /// The table searched.
  final String table;

  /// The error of the table [table].
  DatabaseSearchUnavailableError(this.table)
    : super(
        name: 'DatabaseSearchUnavailableError',
        message:
            'The table $table searches its rows with FTS5, which the SQLite of '
            'the app does not hold. Build the app with sqlite3mc, the hooks '
            'block of the database package in its pubspec.yaml, whose SQLite holds '
            'FTS5.',
      );
}

/// A `page` of a table with `isWithoutRowId`, which cannot be paged.
final class DatabaseWithoutRowIdError extends DatabaseSetupError {
  /// The table of the page.
  final String table;

  /// The error of a page of [table], which has no row id.
  DatabaseWithoutRowIdError(this.table)
    : super(
        name: 'DatabaseWithoutRowIdError',
        message:
            'The table $table is WITHOUT ROWID, and a page starts after the row '
            'id of the last row of the page before: read it with order, '
            'limit and a where on its key instead.',
      );
}

/// A module whose name starts another one, followed by `_`, such as
/// `notes` and `notes_archive`: the table `archive_items` of the first and
/// the table `items` of the second would both be `notes_archive_items`, and
/// each would read the tables of the other as its own.
final class DatabaseOverlappingModuleError extends DatabaseSetupError {
  /// The module refused, migrated for the first time.
  final RawModuleName module;

  /// The module already in the database, or the name the database keeps
  /// for itself, that overlaps [module].
  final String other;

  /// The error of [module], whose name overlaps [other].
  DatabaseOverlappingModuleError({required this.module, required this.other})
    : super(
        name: 'DatabaseOverlappingModuleError',
        message:
            'The module ${module.value} overlaps $other: the name of one '
            'starts the name of the other, followed by _, so their tables '
            'could take the same names. Give the new module a name that '
            'neither starts with ${other}_ nor starts $other, with the '
            'builder option module in build.yaml, before it ships.',
      );
}

/// `Database.compact()` or `Database.rotateKey()` could not run now: a
/// transaction is open, or another connection to the file, such as a
/// background isolate, holds it. Nothing was changed; call it again later.
final class DatabaseBusyError extends DatabaseSetupError {
  /// The call refused, such as `compact`.
  final String operation;

  /// Why it could not run.
  final String reason;

  /// The error of [operation], refused for [reason].
  DatabaseBusyError({required this.operation, required this.reason})
    : super(
        name: 'DatabaseBusyError',
        message:
            'Database.$operation() could not run: $reason. Nothing was '
            'changed: call it again once the transaction has ended and no '
            'other connection to the file is open.',
      );
}
