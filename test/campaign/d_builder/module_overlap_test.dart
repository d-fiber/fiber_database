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

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../../support/scenario_support.dart';
import '../../support/test_module.dart';

TestModule _module(String name) => TestModule(
  name: name,
  migrations: [
    DatabaseMigration.sql(['CREATE TABLE ${name}_items (id INTEGER) STRICT']),
  ],
);

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.releaseAll());

  for (final MapEntry(key: first, value: second) in {'notes': 'notes_archive', 'notes_archive': 'notes'}.entries) {
    test('$second after $first is refused at its first migration, which '
        'creates nothing', () async {
      // Arrange
      final database = sqlite3.openInMemory();
      await leases.open(module: _module(first), database: database);

      // Act
      void lease() => Database.lease(_module(second));

      // Assert
      expect(
        lease,
        throwsA(
          isA<DatabaseOverlappingModuleError>()
              .having((error) => error.other, 'other', first)
              .having((error) => error.message, 'message', contains('their tables could take the same names')),
        ),
      );
      expect(Database.versionOf(ModuleName(second)), 0);
      expect(database.select("SELECT name FROM sqlite_master WHERE name = '${second}_items'"), isEmpty);
    });
  }

  test('names that share a start without the underscore do not overlap', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    await leases.open(module: _module('notes'), database: database);

    // Act
    final lease = leases.track(Database.lease(_module('notesarchive')));

    // Assert
    expect(Database.versionOf(lease.module.name), 1);
  });

  test('the module app overlaps the table of the versions', () async {
    // Arrange
    await Database.initialize(database: sqlite3.openInMemory());

    // Act
    Future<DatabaseLease> open() => leases.open(module: _module('app'));

    // Assert
    await expectLater(
      open,
      throwsA(isA<DatabaseOverlappingModuleError>().having((error) => error.other, 'other', 'app_database')),
    );
  });

  test('two overlapping modules a database already holds keep opening, '
      'only a new one is checked', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    await leases.open(module: _module('notes'), database: database);
    database
      ..execute('CREATE TABLE notes_archive_items (id INTEGER) STRICT')
      ..execute(
        'INSERT INTO app_database_modules (name, version) VALUES '
        "('notes_archive', 1)",
      );

    // Act
    final lease = leases.track(Database.lease(_module('notes_archive')));

    // Assert
    expect(Database.versionOf(lease.module.name), 1);
  });
}
