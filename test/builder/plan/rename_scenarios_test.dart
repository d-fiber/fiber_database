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

import 'package:fiber_database/schema_history.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/builder/history_replay.dart';
import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  List<String> statementsOf({required ModuleHistory history, required int version}) =>
      switch (history.versions[version - 1].step) {
        SqlSchemaStep(:final statements) => statements,
        CodeSchemaStep() => const [],
      };

  void expectUpgrades(ModuleHistory history) {
    for (var version = 1; version < history.versions.length; version++) {
      final database = replayed(history: history, version: version);
      replayOn(database: database, history: history, from: version, to: history.versions.length);
      expect(schemaOf(database: database), schemaOfLastVersion(history), reason: 'from version $version');
      database.close();
    }
  }

  test('a renamed field renames its column and its index, keeps its rows, '
      'and the rename stays harmless once recorded', () async {
    // Arrange
    await fixture.build(
      scenario: 'rename_column',
      files: {
        'note.dart': simpleModel(className: 'Note', fields: ['@Indexed()\n  final String body;']),
      },
    );
    final renamed = {
      'note.dart': simpleModel(className: 'Note', fields: ["@RenamedFrom('body')\n  @Indexed()\n  final String text;"]),
    };

    // Act
    final outcome = await fixture.build(scenario: 'rename_column', files: renamed);
    final again = await fixture.build(scenario: 'rename_column', files: renamed);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.recorded, ['v2']);
    expect(statementsOf(history: outcome.history!, version: 2), [
      'DROP INDEX IF EXISTS "notes_notes_body_index"',
      'ALTER TABLE "notes_notes" RENAME COLUMN "body" TO "text"',
      'CREATE INDEX "notes_notes_text_index" ON "notes_notes" ("text")',
    ]);
    expect(again.recorded, isEmpty);
    expectUpgrades(outcome.history!);
    final database = replayed(history: outcome.history!, version: 1)
      ..execute("INSERT INTO notes_notes (body) VALUES ('kept')");
    replayOn(database: database, history: outcome.history!, from: 1, to: 2);
    expect(database.select('SELECT text FROM notes_notes').single['text'], 'kept');
    database.close();
  });

  test('a renamed table renames itself and the references to it', () async {
    // Arrange
    const folder = '''
@Table(name: 'boxes')
final class Folder {
  const Folder({required this.id, required this.name});

  final int id;
  final String name;
}
''';
    const renamed = '''
@Table(name: 'folders', renamedFrom: 'boxes')
final class Folder {
  const Folder({required this.id, required this.name});

  final int id;
  final String name;
}
''';
    const note = '''
@Table()
final class Note {
  const Note({required this.id, required this.folder});

  final int id;
  final Folder folder;
}
''';
    await fixture.build(scenario: 'rename_table', files: {'note.dart': modelFile('$folder\n$note')});

    // Act
    final outcome = await fixture.build(scenario: 'rename_table', files: {'note.dart': modelFile('$renamed\n$note')});

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(
      statementsOf(history: outcome.history!, version: 2),
      contains('ALTER TABLE "notes_boxes" RENAME TO "notes_folders"'),
    );
    expectUpgrades(outcome.history!);
  });

  test('a rename whose old and new names are both in the last version is '
      'refused', () async {
    // Arrange
    await fixture.build(
      scenario: 'rename_both',
      files: {
        'note.dart': simpleModel(className: 'Note', fields: ['final String body;', 'final String text;']),
      },
    );

    // Act
    final outcome = await fixture.build(
      scenario: 'rename_both',
      files: {
        'note.dart': simpleModel(
          className: 'Note',
          fields: ['final String body;', "@RenamedFrom('body')\n  final String text;"],
        ),
      },
    );

    // Assert
    expect(outcome.error, contains('holds both body and text'));
  });

  test('a seed of the next version records a version that inserts its rows '
      'once, and a seed of a published version is refused', () async {
    // Arrange
    final model = simpleModel(className: 'Tag', fields: ['final String label;']);
    await fixture.build(scenario: 'seed', files: {'tag.dart': model});
    const seed = '''
import 'package:fiber_database/fiber_database.dart';

import 'database.tables.g.dart';

@Seed(2)
List<TagDraft> tags() => const [TagDraft('a'), TagDraft('b')];
''';

    // Act
    final outcome = await fixture.build(scenario: 'seed', files: {'tag.dart': model, 'seed.dart': seed});
    final late = await fixture.build(
      scenario: 'seed',
      files: {'tag.dart': model, 'seed.dart': seed.replaceFirst('@Seed(2)', '@Seed(1)')},
    );
    final gone = await fixture.build(
      scenario: 'seed',
      files: {'tag.dart': model, 'seed.dart': "import 'package:fiber_database/fiber_database.dart';\n"},
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.recorded, ['v2']);
    expect(outcome.history!.versions.last.seeds, ['tags']);
    expect(outcome.code, contains('db.seedRows(database: database, shape: _tagShape, drafts: tags());'));
    expect(outcome.compileErrors, isEmpty);
    expect(late.error, contains('already published without it'));
    expect(gone.error, contains('no @Seed(2) of the package anymore'));
  });

  test('a view is created, replaced when its query changes, and refused '
      'when it does not compile or misses a column', () async {
    // Arrange
    final model = simpleModel(className: 'Note', fields: ['final String text;']);
    String view({required String query, String field = 'total'}) =>
        '''
import 'package:fiber_database/fiber_database.dart';

@DatabaseView(name: 'counts', query: '$query')
final class Count {
  const Count({required this.$field});

  final int $field;
}
''';
    await fixture.build(scenario: 'view', files: {'note.dart': model});

    // Act
    final added = await fixture.build(
      scenario: 'view',
      files: {
        'note.dart': model,
        'view.dart': view(query: 'SELECT count(*) AS total FROM notes_notes'),
      },
    );
    final changed = await fixture.build(
      scenario: 'view',
      files: {
        'note.dart': model,
        'view.dart': view(query: 'SELECT count(id) AS total FROM notes_notes'),
      },
    );
    final broken = await fixture.build(
      scenario: 'view',
      files: {
        'note.dart': model,
        'view.dart': view(query: 'SELECT count(*) AS total FROM ghosts'),
      },
    );
    final missing = await fixture.build(
      scenario: 'view',
      files: {
        'note.dart': model,
        'view.dart': view(query: 'SELECT count(*) AS other FROM notes_notes'),
      },
    );

    // Assert
    expect(added.error, isNull, reason: '$added');
    expect(statementsOf(history: added.history!, version: 2), [
      'CREATE VIEW "notes_counts" AS SELECT count(*) AS total FROM notes_notes',
    ]);
    expect(statementsOf(history: changed.history!, version: 3), [
      'DROP VIEW IF EXISTS "notes_counts"',
      'CREATE VIEW "notes_counts" AS SELECT count(id) AS total FROM notes_notes',
    ]);
    expect(broken.error, contains('no such table: main.ghosts'));
    expect(missing.error, contains('gives no column total'));
    expectUpgrades(changed.history!);
  });

  test('a search added later indexes the rows already stored', () async {
    // Arrange
    await fixture.build(
      scenario: 'search',
      files: {
        'note.dart': simpleModel(className: 'Note', fields: ['final String text;']),
      },
    );

    // Act
    final outcome = await fixture.build(
      scenario: 'search',
      files: {
        'note.dart': simpleModel(className: 'Note', fields: ['@Searchable()\n  final String text;']),
      },
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    final database = replayed(history: outcome.history!, version: 1)
      ..execute("INSERT INTO notes_notes (text) VALUES ('École')");
    replayOn(database: database, history: outcome.history!, from: 1, to: 2);
    expect(
      database
          .select(
            'SELECT rowid FROM notes_notes_search WHERE notes_notes_search '
            "MATCH 'ecole'",
          )
          .length,
      1,
    );
    database.close();
    expectUpgrades(outcome.history!);
  });

  test('an index of several columns is added on its own, a unique one, '
      'a column computed at the insert, and an enum moved to its index are '
      'refused', () async {
    // Arrange
    const priority = 'enum Priority { low, high }\n';
    String note({required String annotation, required String fields}) =>
        '''
$priority
$annotation
final class Note {
  const Note({required this.id, required this.a, required this.b, this.p = Priority.low});

  final int id;
  final String a;
  final int b;
  $fields
}
''';
    await fixture.build(
      scenario: 'groups',
      files: {'note.dart': modelFile(note(annotation: '@Table()', fields: 'final Priority p;'))},
    );

    // Act
    final index = await fixture.build(
      scenario: 'groups',
      files: {
        'note.dart': modelFile(note(annotation: "@Table(indexes: [Index(['a', 'b'])])", fields: 'final Priority p;')),
      },
    );
    final unique = await fixture.build(
      scenario: 'groups',
      files: {
        'note.dart': modelFile(
          note(
            annotation: "@Table(indexes: [Index(['a', 'b'])], unique: [Index(['b', 'a'])])",
            fields: 'final Priority p;',
          ),
        ),
      },
    );
    final byIndex = await fixture.build(
      scenario: 'groups',
      files: {
        'note.dart': modelFile(
          note(annotation: "@Table(indexes: [Index(['a', 'b'])])", fields: '@EnumAs.index()\n  final Priority p;'),
        ),
      },
    );

    // Assert
    expect(index.error, isNull, reason: '$index');
    expect(statementsOf(history: index.history!, version: 2), [
      'CREATE INDEX "notes_notes_a_b_index" ON "notes_notes" ("a", "b")',
    ]);
    expect(unique.error, contains('become unique together'));
    expect(byIndex.error, contains('changes from TEXT (enumeration) to INTEGER (enumIndex)'));
  });

  test('a column computed at the insert cannot be added to a table that '
      'has rows, and a soft delete added later adds its column', () async {
    // Arrange
    await fixture.build(
      scenario: 'later',
      files: {
        'note.dart': simpleModel(className: 'Note', fields: ['final String text;']),
      },
    );

    // Act
    final now = await fixture.build(
      scenario: 'later',
      files: {
        'note.dart': simpleModel(
          className: 'Note',
          fields: ['final String text;', '@Default.now()\n  final DateTime at;'],
        ),
      },
    );
    final soft = await fixture.build(
      scenario: 'later',
      files: {
        'note.dart': simpleModel(
          className: 'Note',
          fields: ['final String text;'],
          annotation: '@Table(isSoftDelete: true)',
        ),
      },
    );

    // Assert
    expect(now.error, contains('computed at each insert'));
    expect(soft.error, isNull, reason: '$soft');
    expect(statementsOf(history: soft.history!, version: 2), [
      'ALTER TABLE "notes_notes" ADD COLUMN "deleted_at" INTEGER',
    ]);
  });
}
