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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../support/builder/history_replay.dart';
import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  Map<String, String> notes({required String scenario, required List<String> fields, String members = ''}) => {
    'note.dart': simpleModel(className: 'Note', fields: fields),
    'steps.dart': stepsFile(members),
  };

  File generated(String scenario) => File('${fixture.root}/lib/$scenario/database.tables.g.dart');

  test('a build of the same models changes no byte of either file', () async {
    // Arrange
    final files = notes(scenario: 'stable', fields: ['final String text;', '@Unique()\n  final String? slug;']);
    await fixture.build(scenario: 'stable', files: files);
    final history = fixture.historyOf('stable').readAsBytesSync();
    final tables = generated('stable').readAsBytesSync();
    final modified = fixture.historyOf('stable').lastModifiedSync();

    // Act
    final outcome = await fixture.build(scenario: 'stable', files: files);

    // Assert
    expect(outcome.recorded, isEmpty);
    expect(fixture.historyOf('stable').readAsBytesSync(), history);
    expect(fixture.historyOf('stable').lastModifiedSync(), modified);
    expect(generated('stable').readAsBytesSync(), tables);
  });

  test('every change that only adds records a version, and a database at '
      'each past version upgrades to the schema of a new install', () async {
    // Arrange
    final steps = [
      ['final String text;', '@Unique()\n  final String? slug;'],
      ['final String text;', '@Unique()\n  final String? slug;', 'final int? a;'],
      ['final String text;', '@Unique()\n  final String? slug;', 'final int? a;', 'final int views;'],
      ['@Indexed()\n  final String text;', '@Unique()\n  final String? slug;', 'final int? a;', 'final int views;'],
      [
        'final String text;',
        'final String? slug;',
        'final int? a;',
        'final int views;',
        '@Unique()\n  final String? code;',
      ],
    ];
    String model(List<String> fields) => fields.contains('final int views;')
        ? simpleModel(className: 'Note', fields: fields).replaceFirst('required this.views', 'this.views = 0')
        : simpleModel(className: 'Note', fields: fields);
    final recorded = <List<String>>[];
    for (final fields in steps) {
      recorded.add((await fixture.build(scenario: 'additive', files: {'note.dart': model(fields)})).recorded);
    }
    final last = await fixture.build(
      scenario: 'additive',
      files: {
        'tag.dart': simpleModel(className: 'Tag', fields: ['final String name;']),
        'note.dart': model(steps.last),
      },
    );
    final history = last.history!;

    // Act
    final upgraded = [
      for (var version = 1; version < history.versions.length; version++)
        () {
          final database = replayed(history: history, version: version);
          database.execute("INSERT INTO notes_notes (text) VALUES ('kept')");
          replayOn(database: database, history: history, from: version, to: history.versions.length);
          final schema = schemaOf(database: database);
          final kept = database.select('SELECT text FROM notes_notes').single;
          database.close();
          return [kept['text'], ...schema];
        }(),
    ];

    // Assert
    expect(recorded, [
      ['v1'],
      ['v2'],
      ['v3'],
      ['v4'],
      ['v5'],
    ]);
    expect(last.recorded, ['v6']);
    final fresh = replayed(history: history);
    addTearDown(fresh.close);
    expect(schemaOf(database: fresh), schemaOfLastVersion(history));
    for (final schema in upgraded) {
      expect(schema, ['kept', ...schemaOfLastVersion(history)]);
    }
  });

  test('every change that could lose rows is refused with what changed', () async {
    // Arrange
    final base = [
      'final String text;',
      'final int? views;',
      '@References(table: Note)\n  final int? parentId;',
      'final String? slug;',
    ];
    final changes = {
      'renamed': ['final String body;', ...base.skip(1)],
      'type': ['final String text;', 'final double? views;', ...base.skip(2)],
      'required': ['final String text;', 'final int views;', ...base.skip(2)],
      'nullable': ['final String? text;', ...base.skip(1)],
      'reference': [
        ...base.take(2),
        '@References(table: Note, onDelete: OnChange.cascade)\n  final int? parentId;',
        base.last,
      ],
      'unique': [...base.take(3), '@Unique()\n  final String? slug;'],
      'new_required': [...base, 'final int count;'],
    };
    final messages = {
      'renamed': 'the column text of notes_notes was removed or renamed',
      'type':
          'the column views of notes_notes changes from INTEGER (integer, '
          'nullable) to REAL (real, nullable)',
      'required': 'the column views of notes_notes becomes required',
      'nullable': 'the column text of notes_notes becomes nullable',
      'reference':
          'the column parent_id of notes_notes changes the row of '
          'another table it refers to',
      'unique': 'the column slug of notes_notes becomes unique',
      'new_required':
          'the column count of notes_notes is new and required '
          'with no default',
    };

    // Act
    final errors = <String, String?>{};
    for (final MapEntry(:key, :value) in changes.entries) {
      await fixture.build(
        scenario: 'refused_$key',
        files: notes(scenario: 'refused_$key', fields: base),
      );
      errors[key] = (await fixture.build(
        scenario: 'refused_$key',
        files: notes(scenario: 'refused_$key', fields: value),
      )).error;
    }

    // Assert
    for (final MapEntry(:key, :value) in messages.entries) {
      expect(errors[key], contains(value), reason: key);
      expect(errors[key], contains('@MigrationStep(2)'), reason: key);
    }
  });

  test('a table that becomes WITHOUT ROWID is refused, as a copy of every '
      'row', () async {
    // Arrange
    final before = {
      'tag.dart': simpleModel(
        className: 'Tag',
        fields: ['final int uses;'],
        key: '@PrimaryKey()\n  final String name;',
      ),
    };
    final after = {
      'tag.dart': simpleModel(
        className: 'Tag',
        fields: ['final int uses;'],
        key: '@PrimaryKey()\n  final String name;',
        annotation: '@Table(isWithoutRowId: true)',
      ),
    };
    await fixture.build(scenario: 'rowid_switch', files: before);

    // Act
    final outcome = await fixture.build(scenario: 'rowid_switch', files: after);

    // Assert
    expect(outcome.error, allOf(contains('the table notes_tags becomes WITHOUT ROWID'), contains('@MigrationStep(2)')));
  });

  test('a table removed from a module whose name holds an underscore '
      'names the suffix to keep', () async {
    // Arrange
    final first = {
      'note.dart': simpleModel(className: 'Note', fields: ['final String text;']),
      'tag.dart': simpleModel(className: 'Tag', fields: ['final String name;']),
    };
    await fixture.build(scenario: 'suffix', files: first, module: 'my_notes');

    // Act
    final outcome = await fixture.build(
      scenario: 'suffix',
      files: {'tag.dart': 'final class Tag {}\n'},
      module: 'my_notes',
    );

    // Assert
    expect(
      outcome.error,
      contains(
        'the table my_notes_tags was removed or renamed (a renamed model '
        "keeps its table with @Table(name: 'tags'),",
      ),
    );
  });

  test('a unique or referring column added with a default is refused, as '
      'every row already stored would take that default', () async {
    // Arrange
    await fixture.build(
      scenario: 'unique_default',
      files: notes(scenario: 'unique_default', fields: ['final String text;']),
    );
    await fixture.build(
      scenario: 'reference_default',
      files: notes(scenario: 'reference_default', fields: ['final String text;']),
    );
    String withDefault({required String field, required String name}) => simpleModel(
      className: 'Note',
      fields: ['final String text;', field],
    ).replaceFirst('required this.$name', 'this.$name = 1');

    // Act
    final unique = await fixture.build(
      scenario: 'unique_default',
      files: {'note.dart': withDefault(field: '@Unique()\n  final int? code;', name: 'code')},
    );
    final reference = await fixture.build(
      scenario: 'reference_default',
      files: {'note.dart': withDefault(field: '@References(table: Note)\n  final int? parentId;', name: 'parentId')},
    );

    // Assert
    expect(
      unique.error,
      contains(
        'the column code of notes_notes is new, unique and has a '
        'default',
      ),
    );
    expect(
      reference.error,
      contains(
        'the column parent_id of notes_notes is new, refers to '
        'another table and has a default',
      ),
    );
  });

  test('a step written by hand, then a change that only adds, records both', () async {
    // Arrange
    await fixture.build(
      scenario: 'manual',
      files: notes(scenario: 'manual', fields: ['final String body;']),
    );
    const step = '''
@MigrationStep(2)
void renameBody(CommonDatabase database) =>
    database.execute('ALTER TABLE notes_notes RENAME COLUMN body TO text');
''';
    final second = await fixture.build(
      scenario: 'manual',
      files: notes(scenario: 'manual', fields: ['final String text;'], members: step),
    );

    // Act
    final third = await fixture.build(
      scenario: 'manual',
      files: notes(scenario: 'manual', fields: ['final String text;', 'final int? views;'], members: step),
    );

    // Assert
    expect(second.recorded, ['v2']);
    expect(third.recorded, ['v3']);
    expect(third.code, contains('ALTER TABLE "notes_notes" ADD COLUMN "views" INTEGER'));
    expect(third.code, contains('db.DatabaseMigration.code(renameBody)'));
  });

  test('two steps written by hand for one version are refused', () async {
    // Arrange
    await fixture.build(
      scenario: 'twice',
      files: notes(scenario: 'twice', fields: ['final String text;']),
    );
    const steps = '''
@MigrationStep(2)
void first(CommonDatabase database) {}

  @MigrationStep(2)
void second(CommonDatabase database) {}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'twice',
      files: notes(scenario: 'twice', fields: ['final String text;'], members: steps),
    );

    // Assert
    expect(outcome.error, contains('The package has two steps for version 2, first and second'));
  });

  test('a step written by hand with no history is refused, as after the '
      'history was deleted', () async {
    // Arrange
    await fixture.build(
      scenario: 'deleted',
      files: notes(scenario: 'deleted', fields: ['final String body;']),
    );
    const step = '''
@MigrationStep(2)
void renameBody(CommonDatabase database) {}
''';
    await fixture.build(
      scenario: 'deleted',
      files: notes(scenario: 'deleted', fields: ['final String text;'], members: step),
    );
    fixture.historyOf('deleted').deleteSync();

    // Act
    final outcome = await fixture.build(
      scenario: 'deleted',
      files: notes(scenario: 'deleted', fields: ['final String text;'], members: step),
    );

    // Assert
    expect(outcome.error, allOf(contains('renameBody is a @MigrationStep(2)'), contains('holds no version of notes')));
  });

  test('a history deleted with no step written by hand starts again at '
      'version 1', () async {
    // Arrange
    await fixture.build(
      scenario: 'restart',
      files: notes(scenario: 'restart', fields: ['final String text;']),
    );
    await fixture.build(
      scenario: 'restart',
      files: notes(scenario: 'restart', fields: ['final String text;', 'final int? a;']),
    );
    fixture.historyOf('restart').deleteSync();

    // Act
    final outcome = await fixture.build(
      scenario: 'restart',
      files: notes(scenario: 'restart', fields: ['final String text;', 'final int? a;']),
    );

    // Assert
    expect(outcome.recorded, ['v1']);
    expect(outcome.history!.versions, hasLength(1));
  });

  test('a history cut short is refused, not read as a shorter one', () async {
    // Arrange
    await fixture.build(
      scenario: 'cut',
      files: notes(scenario: 'cut', fields: ['final String text;']),
    );
    await fixture.build(
      scenario: 'cut',
      files: notes(scenario: 'cut', fields: ['final String text;', 'final int? a;']),
    );
    final text = fixture.historyText('cut');
    fixture.editHistory(scenario: 'cut', text: text.substring(0, text.indexOf('version: 2,')));

    // Act
    final outcome = await fixture.build(
      scenario: 'cut',
      files: notes(scenario: 'cut', fields: ['final String text;', 'final int? a;', 'final int? b;']),
    );

    // Assert
    expect(
      outcome.error,
      allOf(contains('is not a history the builder wrote'), contains('restore it from the history of the code')),
    );
    expect(fixture.historyText('cut'), text.substring(0, text.indexOf('version: 2,')));
  });

  test('a history edited by hand into something else is refused', () async {
    // Arrange
    await fixture.build(
      scenario: 'edited',
      files: notes(scenario: 'edited', fields: ['final String text;']),
    );
    final text = fixture.historyText('edited');
    final edits = {
      'kind': text.replaceFirst('ValueKind.text', 'ValueKind.values.last'),
      'extra': '$text\nconst int other = 1;\n',
      'twice': text.replaceFirst(
        'const ModuleHistory databaseHistory',
        'const ModuleHistory copy = databaseHistory;\n'
            'const ModuleHistory databaseHistory',
      ),
    };

    // Act
    final errors = <String, String?>{};
    for (final MapEntry(:key, :value) in edits.entries) {
      fixture.editHistory(scenario: 'edited', text: value);
      errors[key] = (await fixture.build(
        scenario: 'edited',
        files: notes(scenario: 'edited', fields: ['final String text;']),
      )).error;
    }

    // Assert
    expect(errors['kind'], contains('is not a history the builder wrote'));
    expect(errors['extra'], contains('other is not a constant history'));
    expect(errors['twice'], contains('it holds 2 histories rather than one'));
  });

  test('a history copied from another module is refused', () async {
    // Arrange
    await fixture.build(
      scenario: 'copied',
      files: notes(scenario: 'copied', fields: ['final String text;']),
    );

    // Act
    final outcome = await fixture.build(
      scenario: 'copied',
      files: notes(scenario: 'copied', fields: ['final String text;']),
      module: 'other',
    );

    // Assert
    expect(outcome.error, contains('holds the versions of the module notes, not of other'));
  });

  test('a history of fifty versions builds in a few seconds', () async {
    // Arrange
    final fields = ['final String text;'];
    for (var index = 0; index < 50; index++) {
      fields.add('final int? c$index;');
      await fixture.build(
        scenario: 'long',
        files: notes(scenario: 'long', fields: fields),
      );
    }
    final stopwatch = Stopwatch()..start();

    // Act
    final same = await fixture.build(
      scenario: 'long',
      files: notes(scenario: 'long', fields: fields),
    );
    final unchanged = stopwatch.elapsedMilliseconds;
    final next = await fixture.build(
      scenario: 'long',
      files: notes(scenario: 'long', fields: [...fields, 'final int? last;']),
    );
    final added = stopwatch.elapsedMilliseconds - unchanged;

    // Assert
    expect(same.recorded, isEmpty);
    expect(next.recorded, ['v51']);
    expect(next.history!.versions, hasLength(51));
    expect(unchanged, lessThan(10000));
    expect(added, lessThan(10000));
    printOnFailure('fifty versions: $unchanged ms unchanged, $added ms added');
  });
}
