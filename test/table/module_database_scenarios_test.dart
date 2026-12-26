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

import 'dart:convert';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../support/scenario_support.dart';
import '../support/tables/notes/database.tables.g.dart';
import '../support/tables/notes_bed.dart';
import '../support/tables/stress/database.tables.g.dart';
import '../support/tables/stress_bed.dart';
import '../support/test_module.dart';

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.release());

  test('two typed modules share the database, each at its own version, '
      'and a stream of one sees nothing of the other', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    final notesOpening = initializeNotes(leases: leases, database: database);
    final stressOpening = initializeStress(leases: leases, database: database);
    final otherOpening = initializeStress(leases: leases, database: database);
    final notes = await notesOpening;
    final stress = await stressOpening;
    await otherOpening;
    final seen = <int>[];
    final subscription = notes.notes.all.stream().listen((rows) => seen.add(rows.length));
    await pumpEventQueue();

    // Act
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    notes.notes.insert(const NoteDraft(text: 'a'));
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(Database.versionOf(ModuleName('notes')), 4);
    expect(Database.versionOf(ModuleName('stress')), 4);
    expect(seen, [0, 1]);
  });

  test('a transaction of one module keeps or undoes the writes of another '
      'made inside it, as they share one connection', () async {
    // Arrange
    final database = sqlite3.openInMemory();
    final notes = await initializeNotes(leases: leases, database: database);
    final stress = await initializeStress(leases: leases);
    final seen = <int>[];
    final subscription = stress.measures.all.stream().listen((rows) => seen.add(rows.length));
    await pumpEventQueue();

    // Act
    try {
      notes.transaction(() {
        notes.notes.insert(const NoteDraft(text: 'a'));
        stress.measures.insert(const MeasureDraft());
        throw const FormatException('undo');
      });
    } on FormatException {
      notes.transaction(() => stress.measures.insert(const MeasureDraft()));
    }
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(notes.notes.all.count(), 0);
    expect(stress.measures.all.count(), 1);
    expect(seen, [0, 1]);
  });

  test('a typed write inside the migration of another module is kept with '
      'it, or undone with it when the migration fails', () async {
    // Arrange
    final stress = await initializeStress(leases: leases, database: sqlite3.openInMemory());
    final kept = TestModule(
      name: 'kept',
      migrations: [
        DatabaseMigration.code(
          (_) => stress.transaction(() => stress.measures.insert(const MeasureDraft(label: 'kept'))),
        ),
      ],
    );
    final failed = TestModule(
      name: 'failed',
      migrations: [
        DatabaseMigration.code((_) {
          stress.measures.insert(const MeasureDraft(label: 'lost'));
          throw const FormatException('fails');
        }),
      ],
    );

    // Act
    await leases.open(module: kept);
    Future<DatabaseLease> openFailed() => Database.open(module: failed);

    // Assert
    await expectLater(openFailed, throwsA(isA<DatabaseMigrationError>()));
    expect(stress.measures.all.get().map((row) => row.label).toList(), ['kept']);
    expect(Database.versionOf(ModuleName('failed')), 0);
  });

  test('a typed transaction inside a raw BEGIN is a savepoint, undone by '
      'the raw ROLLBACK', () async {
    // Arrange
    final stress = await initializeStress(leases: leases, database: sqlite3.openInMemory());

    // Act
    stress.database.execute('BEGIN');
    stress.transaction(() => stress.measures.insert(const MeasureDraft()));
    final inside = stress.measures.all.count();
    stress.database.execute('ROLLBACK');

    // Assert
    expect(inside, 1);
    expect(stress.measures.all.count(), 0);
  });

  test('the typed tables of an encrypted file keep no text in clear on the '
      'disk', () async {
    // Arrange
    final folder = DatabaseFolder();
    addTearDown(folder.delete);
    final stress = await initializeStress(leases: leases, database: await folder.open());
    const secret = 'a secret written through the typed tables';

    // Act
    stress.measures.all.insert([for (var index = 0; index < 100; index++) const MeasureDraft(label: secret)]);
    stress.database.execute('PRAGMA wal_checkpoint(TRUNCATE)');

    // Assert
    expect(containsBytes(haystack: folder.bytes, needle: utf8.encode(secret)), isFalse);
    expect(containsBytes(haystack: folder.bytes, needle: utf8.encode('stress_measures')), isFalse);
    expect(stress.measures.where((o) => o.label.eq(secret)).count(), 100);
  });

  test('a typed module opened again after the file closed reads its rows '
      'and runs no migration', () async {
    // Arrange
    final folder = DatabaseFolder();
    addTearDown(folder.delete);
    final first = StressTables();
    await first.initialize(database: await folder.open());
    first.measures.insert(const MeasureDraft(label: 'kept'));
    await first.dispose();

    // Act
    final again = await initializeStress(leases: leases, database: await folder.open());

    // Assert
    expect(again.measures.all.one()?.label, 'kept');
    expect(Database.versionOf(ModuleName('stress')), 4);
  });

  test('a typed module at a newer version in the file is refused, as a '
      'module written by hand is', () async {
    // Arrange
    final folder = DatabaseFolder();
    addTearDown(folder.delete);
    final newer = TestModule(
      name: 'stress',
      migrations: [
        ...StressTables.module.migrations,
        const DatabaseMigration.sql(['SELECT 1']),
      ],
    );
    (await Database.open(module: newer, database: await folder.open())).release();
    final database = await folder.open();
    addTearDown(database.close);

    // Act
    Future<DatabaseLease> open() => Database.open(module: StressTables.module, database: database);

    // Assert
    await expectLater(open, throwsA(isA<DatabaseDowngradeError>()));
  });
}
