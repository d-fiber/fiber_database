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

import 'package:fiber_database/src/schema/comparison/migration_draft.dart';
import 'package:fiber_database/src/schema/comparison/schema_comparison.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/foreign_key.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:fiber_database/src/schema/version/schema_step.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../support/builder/history_replay.dart';
import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

String _note({required List<String> fields, String annotation = '@Table()', String key = 'final int id;'}) =>
    simpleModel(className: 'Note', fields: fields, annotation: annotation, key: key);

const String _trash = '@Table(isSoftDelete: true)';

/// The statements of the step of the last version of [outcome].
List<String> _lastStep(TablesOutcome outcome) => (outcome.history!.versions.last.step as SqlSchemaStep).statements;

/// The indexes of [database], as `name unique partial on columns`.
List<String> _indexes(Database database) => [
  for (final line in schemaOf(database: database))
    if (line.trim().startsWith('index')) line.trim(),
];

/// Two related tables: a tag, and a note that refers to it.
String _tagged({String tag = '@Table()', String tagFields = ''}) => modelFile('''
$tag
final class Tag {
  const Tag({required this.id, required this.name${tagFields.isEmpty ? '' : ', required this.version'}});

  final int id;

  final String name;

  $tagFields
}

@Table()
final class Note {
  const Note({required this.id, required this.tag});

  final int id;

  @References(onDelete: OnChange.cascade)
  final Tag tag;
}
''');

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  group('@Unique on a table with soft delete', () {
    test('a trashed row no longer blocks a new row of the same value, two '
        'live rows still do', () async {
      // Arrange
      final outcome = await fixture.build(
        scenario: 'live_unique',
        files: {
          'note.dart': _note(fields: ['@Unique()\n  final String email;'], annotation: _trash),
        },
      );
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      database.execute("INSERT INTO notes_notes (email, deleted_at) VALUES ('a@b.c', 1)");

      // Act
      database.execute("INSERT INTO notes_notes (email) VALUES ('a@b.c')");
      void second() => database.execute("INSERT INTO notes_notes (email) VALUES ('a@b.c')");

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(second, throwsA(isA<SqliteException>()));
      expect(_indexes(database), ['index notes_notes_email_unique unique=1 partial on email']);
      expect(fixture.historyText('live_unique'), contains('isUniqueAmongLive'));
    });

    test('a unique group leaves the trash out too', () async {
      // Arrange
      final model = _note(
        fields: ['final String a;', 'final String b;'],
        annotation: "@Table(isSoftDelete: true, unique: [Index(['a', 'b'])])",
      );

      // Act
      final outcome = await fixture.build(scenario: 'live_group', files: {'note.dart': model});

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(
        _lastStep(outcome),
        contains(
          'CREATE UNIQUE INDEX "notes_notes_a_b_unique" ON "notes_notes" '
          '("a", "b") WHERE "deleted_at" IS NULL',
        ),
      );
    });

    test('a table without soft delete keeps a full unique index, and a soft '
        'delete without @Unique records nothing about it', () async {
      // Arrange
      final plain = _note(fields: ['@Unique()\n  final String email;']);
      final trashed = _note(fields: ['final String email;'], annotation: _trash);

      // Act
      final first = await fixture.build(scenario: 'full_unique', files: {'note.dart': plain});
      final second = await fixture.build(scenario: 'trash_only', files: {'note.dart': trashed});

      // Assert
      expect(_lastStep(first).join(), isNot(contains('WHERE')));
      expect(fixture.historyText('trash_only'), isNot(contains('isUniqueAmongLive')));
      expect(second.history!.versions.last.tables.single.isUniqueAmongLive, false);
    });

    test('a unique index of an older build becomes partial in a recorded '
        'version, and the rows stored stay', () async {
      // Arrange
      final model = {
        'note.dart': _note(fields: ['@Unique()\n  final String email;'], annotation: _trash),
      };
      await fixture.build(scenario: 'older', files: model);
      final older = fixture
          .historyText('older')
          .replaceAll(', isUniqueAmongLive: true', '')
          .replaceAll('isUniqueAmongLive: true,', '')
          .replaceAll(' WHERE "deleted_at" IS NULL', '');
      fixture.editHistory(scenario: 'older', text: older);
      final first = await fixture.build(scenario: 'older', files: model);
      expect(first.recorded, ['v2'], reason: '$first');
      fixture.editHistory(scenario: 'older', text: older);
      final database = replayed(history: first.history!, version: 1);
      addTearDown(database.close);
      database.execute("INSERT INTO notes_notes (email, deleted_at) VALUES ('a', 1)");

      // Act
      final outcome = await fixture.build(scenario: 'older', files: model);
      replayOn(database: database, history: outcome.history!, from: 1, to: 2);
      database.execute("INSERT INTO notes_notes (email) VALUES ('a')");

      // Assert
      expect(outcome.recorded, ['v2']);
      expect(_lastStep(outcome), [
        'DROP INDEX IF EXISTS "notes_notes_email_unique"',
        'CREATE UNIQUE INDEX "notes_notes_email_unique" ON "notes_notes" ("email") WHERE "deleted_at" IS NULL',
      ]);
      expect(schemaOf(database: database), schemaOfLastVersion(outcome.history!));
      expect(database.select('SELECT email FROM notes_notes').length, 2);
    });

    test('a soft delete turned on makes the unique index of the table '
        'partial, in the same version', () async {
      // Arrange
      final fields = ['@Unique()\n  final String email;'];
      await fixture.build(
        scenario: 'trash_later',
        files: {'note.dart': _note(fields: fields)},
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'trash_later',
        files: {'note.dart': _note(fields: fields, annotation: _trash)},
      );
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);

      // Assert
      expect(outcome.recorded, ['v2']);
      expect(_lastStep(outcome).last, endsWith('WHERE "deleted_at" IS NULL'));
      expect(schemaOf(database: database), schemaOfLastVersion(outcome.history!));
    });

    test('the first unique column of a table with soft delete is added '
        'partial', () async {
      // Arrange
      await fixture.build(
        scenario: 'first_unique',
        files: {
          'note.dart': _note(fields: ['final String text;'], annotation: _trash),
        },
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'first_unique',
        files: {
          'note.dart': _note(fields: ['final String text;', '@Unique()\n  final String? slug;'], annotation: _trash),
        },
      );
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);

      // Assert
      expect(outcome.recorded, ['v2'], reason: '$outcome');
      expect(_indexes(database), ['index notes_notes_slug_unique unique=1 partial on slug']);
    });
  });

  group('the module name', () {
    for (final module in ['app', 'app_database_extra']) {
      test('$module, which overlaps the table of the versions, is refused '
          'at build time', () async {
        // Act
        final outcome = await fixture.build(
          scenario: 'module_$module',
          files: {
            'note.dart': _note(fields: ['final String text;']),
          },
          module: module,
        );

        // Assert
        expect(outcome.error, contains('overlaps app_database'));
      });
    }
  });

  group('every model removed', () {
    test('is refused with the builder option to set, never a step', () async {
      // Arrange
      await fixture.build(
        scenario: 'all_gone',
        files: {
          'note.dart': _note(fields: ['final String text;']),
        },
      );

      // Act
      final outcome = await fixture.build(scenario: 'all_gone', files: {'note.dart': modelFile('final class Note {}')});

      // Assert
      expect(
        outcome.error,
        allOf(
          contains('no @Table model is left'),
          contains('version 1: notes_notes'),
          contains('allow_drop_tables: true'),
          contains('records version 2, which drops'),
          isNot(contains('@MigrationStep')),
        ),
      );
    });

    test('with allow_drop_tables records a version that drops every table, '
        'its lists and its search, and opens the module still', () async {
      // Arrange
      await fixture.build(
        scenario: 'drop_all',
        files: {
          'note.dart': modelFile('''
@Table()
final class Tag {
  const Tag({required this.id});

  final int id;
}

@Table()
final class Note {
  const Note({required this.id, required this.text, required this.tags});

  final int id;

  @Searchable()
  final String text;

  final List<Tag> tags;
}
'''),
        },
      );
      final empty = {'note.dart': modelFile('final class Note {}')};

      // Act
      final outcome = await fixture.build(
        scenario: 'drop_all',
        files: empty,
        isDropTablesAllowed: true,
        usage: '''
import 'database.tables.g.dart';

Future<void> use() async {
  final tables = NotesTables();
  await tables.initialize(isInMemory: true);
  await tables.dispose();
}
''',
      );
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      final again = await fixture.build(scenario: 'drop_all', files: empty);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(outcome.recorded, ['v2']);
      expect(outcome.history!.versions.last.tables, isEmpty);
      expect(database.select("SELECT name FROM sqlite_master WHERE name LIKE 'notes%'"), isEmpty);
      expect(again.error, isNull, reason: '$again');
      expect(again.recorded, isEmpty);
    });

    test('one model removed with allow_drop_tables drops its table only', () async {
      // Arrange
      final tag = _note(fields: ['final String text;']);
      final both = tag.replaceFirst(
        '@Table()',
        '@Table()\nfinal class Tag {\n  const Tag({required this.id});\n\n'
            '  final int id;\n}\n\n@Table()',
      );
      await fixture.build(scenario: 'drop_one', files: {'note.dart': both});

      // Act
      final outcome = await fixture.build(scenario: 'drop_one', files: {'note.dart': tag}, isDropTablesAllowed: true);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.recorded, ['v2']);
      expect(_lastStep(outcome), ['DROP TABLE IF EXISTS "notes_tags"']);
    });
  });

  group('a changed default', () {
    test('that the inserts always write is recorded with no statement', () async {
      // Arrange
      String model(String value) =>
          _note(fields: ['final int count;']).replaceFirst('required this.count', 'this.count = $value');
      await fixture.build(scenario: 'default', files: {'note.dart': model('1')});

      // Act
      final outcome = await fixture.build(scenario: 'default', files: {'note.dart': model('2')});
      final again = await fixture.build(scenario: 'default', files: {'note.dart': model('2')});

      // Assert
      expect(outcome.recorded, ['v2']);
      expect(_lastStep(outcome), isEmpty);
      expect(outcome.history!.versions.last.tables.single.column('count')!.defaultSql, '2');
      expect(again.recorded, isEmpty);
    });

    test('that an insert leaves out copies the table, keeping its rows, its '
        'references, its indexes and its key counter', () {
      // Arrange
      const id = ColumnSchema(
        name: 'id',
        kind: ValueKind.integer,
        isRequired: true,
        isPrimary: true,
        isAutoIncrement: true,
      );
      TableSchema tags(String level) => TableSchema(
        name: 'notes_tags',
        columns: [
          id,
          const ColumnSchema(name: 'name', kind: ValueKind.text, isRequired: true, isUnique: true),
          ColumnSchema(name: 'level', kind: ValueKind.integer, isRequired: true, defaultSql: level),
        ],
      );
      const notes = TableSchema(
        name: 'notes_notes',
        columns: [
          id,
          ColumnSchema(
            name: 'tag_id',
            kind: ValueKind.integer,
            isRequired: true,
            isIndexed: true,
            references: ForeignKey(table: 'notes_tags', column: 'id', onDelete: OnChange.cascade),
          ),
        ],
      );
      final database = sqlite3.openInMemory()..execute('PRAGMA foreign_keys = ON');
      addTearDown(database.close);
      for (final table in [tags('1'), notes]) {
        table.createStatements.forEach(database.execute);
      }
      database
        ..execute("INSERT INTO notes_tags (name) VALUES ('a'), ('b'), ('c')")
        ..execute('INSERT INTO notes_notes (tag_id) VALUES (1), (2)')
        ..execute('DELETE FROM notes_tags WHERE id = 3');

      // Act
      final draft = MigrationDraft.of(
        SchemaComparison(
          module: 'notes',
          previous: [tags('1'), notes],
          current: [tags('5'), notes],
          unwritten: const {
            'notes_tags': {'level'},
          },
        ).differences,
      );
      database
        ..execute('PRAGMA foreign_keys = OFF')
        ..execute('BEGIN');
      draft.statements.forEach(database.execute);
      database
        ..execute('COMMIT')
        ..execute('PRAGMA foreign_keys = ON')
        ..execute("INSERT INTO notes_tags (name) VALUES ('d')");

      // Assert
      expect(draft.isAutomatic, isTrue);
      expect(draft.changes.single, contains('the table is copied'));
      expect(database.select('SELECT id, name, level FROM notes_tags ORDER BY id'), [
        {'id': 1, 'name': 'a', 'level': 1},
        {'id': 2, 'name': 'b', 'level': 1},
        {'id': 4, 'name': 'd', 'level': 5},
      ]);
      expect(database.select('SELECT * FROM notes_notes').length, 2);
      expect(database.select('PRAGMA foreign_key_check'), isEmpty);
      final fresh = sqlite3.openInMemory();
      addTearDown(fresh.close);
      for (final table in [tags('5'), notes]) {
        table.createStatements.forEach(fresh.execute);
      }
      expect(schemaOf(database: database), schemaOf(database: fresh));
    });
  });

  group('a column the table keeps, added to a table that has rows', () {
    test('@CreatedAt takes the time of the migration', () async {
      // Arrange
      await fixture.build(
        scenario: 'created',
        files: {
          'note.dart': _note(fields: ['final String text;']),
        },
      );
      final outcome = await fixture.build(
        scenario: 'created',
        files: {
          'note.dart': _note(fields: ['final String text;', '@CreatedAt()\n  final DateTime at;']),
        },
      );
      final database = replayed(history: outcome.history!, version: 1);
      addTearDown(database.close);
      database.execute("INSERT INTO notes_notes (text) VALUES ('kept')");
      final before = DateTime.now().microsecondsSinceEpoch;

      // Act
      replayOn(database: database, history: outcome.history!, from: 1, to: 2);

      // Assert
      final at = database.select('SELECT at FROM notes_notes').single['at'];
      expect(outcome.recorded, ['v2'], reason: '$outcome');
      expect(at, isA<int>());
      expect((at as int) - before, lessThan(5000000));
      expect(before - at, lessThan(5000000));
      expect(schemaOf(database: database), schemaOfLastVersion(outcome.history!));
    });

    test('@Version takes 1, and @CreatedAt the time of an @UpdatedAt the '
        'table already kept', () async {
      // Arrange
      await fixture.build(
        scenario: 'stamped',
        files: {
          'note.dart': _note(fields: ['@UpdatedAt()\n  final DateTime updated;']),
        },
      );
      final outcome = await fixture.build(
        scenario: 'stamped',
        files: {
          'note.dart': _note(
            fields: [
              '@UpdatedAt()\n  final DateTime updated;',
              '@CreatedAt()\n  final DateTime created;',
              '@Version()\n  final int version;',
            ],
          ),
        },
      );
      final database = replayed(history: outcome.history!, version: 1);
      addTearDown(database.close);
      database.execute('INSERT INTO notes_notes (updated) VALUES (42)');

      // Act
      replayOn(database: database, history: outcome.history!, from: 1, to: 2);

      // Assert
      expect(outcome.recorded, ['v2'], reason: '$outcome');
      expect(database.select('SELECT updated, created, version FROM notes_notes'), [
        {'updated': 42, 'created': 42, 'version': 1},
      ]);
    });

    test('in a table others refer to, keeps their rows and references', () async {
      // Arrange
      await fixture.build(scenario: 'parent', files: {'note.dart': _tagged()});
      final outcome = await fixture.build(
        scenario: 'parent',
        files: {'note.dart': _tagged(tagFields: '@Version()\n  final int version;')},
      );
      final database = replayed(history: outcome.history!, version: 1);
      addTearDown(database.close);
      database
        ..execute("INSERT INTO notes_tags (name) VALUES ('a')")
        ..execute('INSERT INTO notes_notes (tag_id) VALUES (1)');

      // Act
      replayOn(database: database, history: outcome.history!, from: 1, to: 2);

      // Assert
      expect(outcome.recorded, ['v2'], reason: '$outcome');
      expect(database.select('SELECT tag_id FROM notes_notes'), [
        {'tag_id': 1},
      ]);
      expect(database.select('PRAGMA foreign_key_check'), isEmpty);
      expect(schemaOf(database: database), schemaOfLastVersion(outcome.history!));
    });

    test('beside a change the builder refuses, tells what the step must do '
        'for it, never a constant default', () async {
      // Arrange
      await fixture.build(
        scenario: 'stamp_refused',
        files: {
          'note.dart': _note(fields: ['final String text;']),
        },
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'stamp_refused',
        files: {
          'note.dart': _note(fields: ['final int text;', '@CreatedAt()\n  final DateTime at;']),
        },
      );

      // Assert
      expect(
        outcome.error,
        allOf(
          contains(
            'the column at of notes_notes is new and required, kept by the '
            'table: the rows already stored take the time of the migration',
          ),
          contains('the step copies the table'),
          contains('AS at'),
          isNot(contains('constant default')),
        ),
      );
    });
  });

  group('a redundant index', () {
    test('over the fields of a key of several fields is refused', () async {
      // Arrange
      final model = modelFile('''
@Table(primaryKey: ['a', 'b'], indexes: [Index(['a', 'b'])])
final class Note {
  const Note({required this.a, required this.b});

  final int a;

  final int b;
}
''');

      // Act
      final outcome = await fixture.build(scenario: 'key_index', files: {'note.dart': model});

      // Assert
      expect(outcome.error, contains('the primary key already indexes them, remove this index'));
    });
  });

  group('the tables a delete reaches', () {
    test('follow the cascades from table to table and the references set '
        'to null, not the restricted ones', () async {
      // Arrange
      final model = modelFile('''
@Table(onDelete: OnChange.cascade)
final class Shelf {
  const Shelf({required this.id});

  final int id;
}

@Table(onDelete: OnChange.cascade)
final class Book {
  const Book({required this.id, required this.shelf});

  final int id;

  final Shelf shelf;
}

@Table()
final class Page {
  const Page({required this.id, required this.book});

  final int id;

  final Book book;
}

@Table()
final class Lamp {
  const Lamp({required this.id, this.shelf});

  final int id;

  @References(onDelete: OnChange.setNull)
  final Shelf? shelf;
}

@Table()
final class Sign {
  const Sign({required this.id, required this.shelf});

  final int id;

  @References(onDelete: OnChange.restrict)
  final Shelf shelf;
}
''');

      // Act
      final outcome = await fixture.build(scenario: 'cascades', files: {'shelf.dart': model});

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(outcome.code, contains("cascades: ['notes_books', 'notes_pages', 'notes_lamps'],"));
      expect(outcome.code, contains("cascades: ['notes_pages'],"));
    });
  });
}
