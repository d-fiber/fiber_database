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

import '../support/test_module.dart';

void main() {
  TestModule notes() => TestModule(
    name: 'notes',
    migrations: const [
      DatabaseMigration.sql(['CREATE TABLE notes_items (text TEXT) STRICT']),
    ],
  );

  tearDown(Database.reset);

  test('a lease never released keeps the next test on the database of the first', () async {
    // Arrange
    final first = await Database.open(module: notes(), database: sqlite3.openInMemory());
    first.database.execute("INSERT INTO notes_items VALUES ('left by the first test')");

    // Act
    Database.reset();
    final second = await Database.open(module: notes(), database: sqlite3.openInMemory());

    // Assert
    expect(second.database.select('SELECT * FROM notes_items'), isEmpty);
  });

  test('reset forgets the leases and closes the database', () async {
    // Arrange
    final lease = await Database.open(module: notes(), database: sqlite3.openInMemory());

    // Act
    Database.reset();

    // Assert
    expect(Database.isInitialized.value, isFalse);
    expect(Database.leaseCount, 0);
    expect(lease.isReleased, isTrue);
    expect(() => lease.database, throwsA(isA<DatabaseLeaseReleasedError>()));
  });

  test('a lease taken before reset and released after it leaves the next database open', () async {
    // Arrange
    final old = await Database.open(module: notes(), database: sqlite3.openInMemory());
    Database.reset();
    final current = await Database.open(module: notes(), database: sqlite3.openInMemory());

    // Act
    old.release();

    // Assert
    expect(Database.isInitialized.value, isTrue);
    expect(Database.leaseCount, 1);
    expect(current.database.select('SELECT * FROM notes_items'), isEmpty);
  });

  test('reset before any open does nothing', () {
    // Act
    Database.reset();

    // Assert
    expect(Database.isInitialized.value, isFalse);
  });
}
