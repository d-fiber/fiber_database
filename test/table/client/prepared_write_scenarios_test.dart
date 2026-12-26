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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/statements.dart';
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog/writer.dart';
import '../../support/tables/catalog_bed.dart';
import '../../support/tables/library/country.dart';
import '../../support/tables/library_bed.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/folder.dart';
import '../../support/tables/notes/sample.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/mark.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/tables/values/priority.dart';
import '../../support/tables/values/title.dart';

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.release());

  Sample sampleOf({required String id, double? maybeReal}) => Sample(
    id: id,
    integer: 1,
    real: 1.5,
    flag: true,
    text: 'a',
    moment: DateTime.utc(2026),
    span: Duration.zero,
    bytes: Uint8List(0),
    priority: Priority.low,
    title: const Title('a'),
    maybeReal: maybeReal,
  );

  test('an insert answers the key SQLite gave without reading the row back', () async {
    // Arrange
    final notes = await initializeNotes(leases: leases);

    // Act
    late final Folder first;
    late final Folder second;
    final statements = statementsDuring(
      database: notes.lease.database,
      action: () {
        first = notes.folders.insert(const FolderDraft('a')).orThrow();
        second = notes.folders.insert(const FolderDraft('b')).orThrow();
      },
    );

    // Assert
    expect([first.id, second.id], [1, 2]);
    expect(notes.folders.key(2).get()?.name, 'b');
    expect(statements.where((sql) => sql.contains('RETURNING')), isEmpty);
  });

  test('a row id key is given by SQLite, without reading the row back', () async {
    // Arrange
    final stress = await initializeStress(leases: leases);
    final first = stress.marks.insert(const MarkDraft('a')).orThrow();

    // Act
    late final Mark second;
    final statements = statementsDuring(
      database: stress.lease.database,
      action: () => second = stress.marks.insert(const MarkDraft('b')).orThrow(),
    );

    // Assert
    expect([first.id, second.id], [1, 2]);
    expect(stress.marks.key(2).get()?.label, 'b');
    expect(statements.where((sql) => sql.contains('RETURNING')), isEmpty);
    expect(statements.where((sql) => sql.contains('sqlite_sequence')), isEmpty);
  });

  test('a row id key may give back the key of the last row deleted', () async {
    // Arrange
    final stress = await initializeStress(leases: leases);
    stress.marks.insert(const MarkDraft('a')).orThrow();
    final last = stress.marks.insert(const MarkDraft('b')).orThrow();
    stress.marks.key(last.id).delete();

    // Act
    final next = stress.marks.insert(const MarkDraft('c')).orThrow();

    // Assert
    expect(next.id, last.id);
    expect(
      stress.lease.database.select("SELECT sql FROM sqlite_master WHERE name = 'stress_marks'").single['sql'],
      isNot(contains('AUTOINCREMENT')),
    );
  });

  test('all.insert runs one statement in one transaction', () async {
    // Arrange
    final notes = await initializeNotes(leases: leases);
    const drafts = [FolderDraft('a'), FolderDraft('b'), FolderDraft('c')];

    // Act
    final statements = statementsDuring(
      database: notes.lease.database,
      action: () => notes.folders.all.insert(drafts).orThrow(),
    );

    // Assert
    expect(statements.where((sql) => sql.startsWith('INSERT')).toSet(), hasLength(1));
    expect(statements.where((sql) => sql.startsWith('INSERT')), hasLength(3));
    expect(statements.where((sql) => sql.startsWith('BEGIN')), hasLength(1));
    expect(notes.folders.all.count(), 3);
  });

  test('a save of a row the table knows whole reads nothing back', () async {
    // Arrange
    final library = await initializeLibrary(leases: leases);
    library.countries.save(const Country(id: 'fr', name: 'France'));

    // Act
    late final Country stored;
    final statements = statementsDuring(
      database: library.lease.database,
      action: () => stored = library.countries.save(const Country(id: 'fr', name: 'République française')).orThrow(),
    );

    // Assert
    expect(stored.name, 'République française');
    expect(library.countries.key('fr').get()?.name, 'République française');
    expect(statements.where((sql) => sql.contains('RETURNING')), isEmpty);
  });

  test('a save of a row with a version reads the row back', () async {
    // Arrange
    final catalog = await initializeCatalog(leases);
    final writer = writerOf(db: catalog, name: 'Ann');

    // Act
    late final Writer stored;
    final statements = statementsDuring(
      database: catalog.lease.database,
      action: () => stored = catalog.writers.save(writer.copyWith(name: 'Anne')).orThrow(),
    );

    // Assert
    expect(stored.version, writer.version + 1);
    expect(stored.createdAt, writer.createdAt);
    expect(statements.where((sql) => sql.contains('RETURNING')), hasLength(1));
  });

  test('a double that is not a number is answered as null, as stored', () async {
    // Arrange
    final notes = await initializeNotes(leases: leases);

    // Act
    final inserted = notes.samples.insert(sampleOf(id: 'inserted', maybeReal: double.nan)).orThrow();
    final upserted = notes.samples.save(sampleOf(id: 'upserted', maybeReal: double.nan)).orThrow();

    // Assert
    expect(inserted.maybeReal, isNull);
    expect(upserted.maybeReal, isNull);
    expect(notes.samples.key('inserted').get()?.maybeReal, isNull);
    expect(notes.samples.key('upserted').get()?.maybeReal, isNull);
  });

  test('a write after a migration changed its table runs again', () async {
    // Arrange
    final library = await initializeLibrary(leases: leases);
    library.countries.save(const Country(id: 'fr', name: 'France'));
    library.lease.database.execute('ALTER TABLE library_countries ADD COLUMN note TEXT');

    // Act
    final result = library.countries.save(const Country(id: 'fr', name: 'République française'));

    // Assert
    expect(result, isA<Written<Country>>());
    expect(library.countries.key('fr').get()?.name, 'République française');
  });

  test('the tables of a new lease prepare their own statements', () async {
    // Arrange
    final first = await initializeLibrary(leases: leases);
    first.countries.save(const Country(id: 'fr', name: 'France'));
    leases.release();

    // Act
    final second = await initializeLibrary(leases: leases);
    final result = second.countries.save(const Country(id: 'it', name: 'Italia'));

    // Assert
    expect(result, isA<Written<Country>>());
    expect(second.countries.all.count(), 1);
    expect(() => first.countries.save(const Country(id: 'es', name: 'España')), throwsA(isA<NotInitializedError>()));
  });
}
