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
import 'package:fiber_database/schema_history.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.schema.g.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/label.dart';
import '../../support/tables/notes/note.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/values/priority.dart';
import '../../support/test_module.dart';

SchemaVersion _version(int version) => databaseHistory.versions[version - 1];

/// The module of the tests stopped at [version].
TestModule _notesAt(int version) =>
    TestModule(name: 'notes', migrations: NotesTables.module.migrations.sublist(0, version));

List<String> _columnsOf({required CommonDatabase database, required String table}) =>
    database.select('PRAGMA table_info($table)').map((row) => row['name']! as String).toList();

List<String> _indexesOf(CommonDatabase database) => database
    .select(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND "
      "name LIKE 'notes_%' ORDER BY name",
    )
    .map((row) => row['name']! as String)
    .toList();

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;

  setUp(() {
    leases = LeaseTracker();
    folder = DatabaseFolder();
  });

  tearDown(() {
    leases.release();
    folder.delete();
  });

  test('the migrations replay the steps of the history in order', () {
    // Arrange
    const module = NotesTables.module;

    // Act
    final migrations = module.migrations;

    // Assert
    expect(module.version, 4);
    expect(migrations[0], isA<SqlMigration>());
    expect(migrations[1], isA<SqlMigration>());
    expect(migrations[2], isA<CodeMigration>());
    expect(migrations[3], isA<SqlMigration>());
    expect((migrations[0] as SqlMigration).statements, (_version(1).step as SqlSchemaStep).statements);
  });

  test('a database at version 1 keeps its rows up to version 4', () async {
    // Arrange
    final old = await Database.open(module: _notesAt(1), database: await folder.open());
    old.database
      ..execute("INSERT INTO notes_folders (name) VALUES ('home')")
      ..execute("INSERT INTO notes_notes (body, folder_id) VALUES ('a', 1)")
      ..execute("INSERT INTO notes_notes (body) VALUES ('b')");
    old.release();

    // Act
    final notes = await initializeNotes(leases: leases, database: await folder.open());

    // Assert
    expect(Database.versionOf(ModuleName('notes')), 4);
    final rows = notes.notes.order(column: (o) => o.id).get();
    expect(rows.map((row) => row.text).toList(), ['a', 'b']);
    expect(rows.map((row) => row.folderId).toList(), [1, null]);
    expect(rows.map((row) => row.priority).toList(), [Priority.normal, Priority.normal]);
    expect(rows.first.pinnedAt, isNull);
    expect(notes.folders.all.one()!.name, 'home');
  });

  test('an upgraded database has the tables of the last version', () async {
    // Arrange
    (await Database.open(module: _notesAt(1), database: await folder.open())).release();

    // Act
    final notes = await initializeNotes(leases: leases, database: await folder.open());

    // Assert
    final last = _version(4);
    for (final table in last.tables) {
      expect(
        _columnsOf(database: notes.database, table: table.name),
        table.columns.map((column) => column.name).toList(),
      );
    }
    expect(
      _indexesOf(notes.database),
      [
        for (final table in last.tables)
          for (final index in table.indexes) index.name,
      ]..sort(),
    );
  });

  test('a database at version 2 runs only the step written by hand', () async {
    // Arrange
    final old = await Database.open(module: _notesAt(2), database: await folder.open());
    old.database.execute("INSERT INTO notes_notes (body, priority) VALUES ('kept', 'high')");
    old.release();

    // Act
    final notes = await initializeNotes(leases: leases, database: await folder.open());

    // Assert
    final note = notes.notes.all.one()!;
    expect(note.text, 'kept');
    expect(note.priority, Priority.high);
  });

  test('a database at version 1 takes the relation and the list version 2 '
      'added, on the rows it kept', () async {
    // Arrange
    final old = await Database.open(module: _notesAt(1), database: await folder.open());
    old.database.execute("INSERT INTO notes_notes (body) VALUES ('kept')");
    old.release();

    // Act
    final notes = await initializeNotes(leases: leases, database: await folder.open());
    final home = notes.labels.insert(const LabelDraft('home')).orThrow();
    final work = notes.labels.insert(const LabelDraft('work')).orThrow();
    final kept = notes.notes.all.one()!;
    notes.notes.update(Note(id: kept.id, text: kept.text, label: home, labels: [work, home]));

    // Assert
    final read = notes.notes.key(kept.id).get();
    expect(read?.label?.name, 'home');
    expect((read?.labels ?? <Label>[]).map((label) => label.name).toList(), ['work', 'home']);
  });

  test('dispose gives the lease back, after which the tables throw', () async {
    // Arrange
    final notes = NotesTables();
    await notes.initialize(database: await folder.open());

    // Act
    await notes.dispose();
    await notes.dispose();

    // Assert
    expect(Database.isInitialized.value, isFalse);
    expect(() => notes.notes.all.count(), throwsA(isA<NotInitializedError>()));
  });
}
