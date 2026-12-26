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

import 'package:flutter_test/flutter_test.dart';

import '../../support/builder/history_replay.dart';
import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

/// A model before and after a change, and what the builder makes of it:
/// the line of its refusal, or `null` when it records [recorded].
final class _Change {
  final String name;
  final String before;
  final String after;
  final String? refusal;
  final List<String> recorded;

  const _Change({
    required this.name,
    required this.before,
    required this.after,
    this.refusal,
    this.recorded = const [],
  });
}

String _note({
  required List<String> fields,
  String annotation = '@Table()',
  String key = 'final int id;',
  String before = '',
}) => simpleModel(
  className: 'Note',
  fields: fields,
  annotation: annotation,
  key: key,
).replaceFirst('$annotation\n', '$before\n\n$annotation\n');

String _defaulted({required String model, required String field, required String value}) =>
    model.replaceFirst('required this.$field', 'this.$field = $value');

String _related({String tag = '@Table()', String field = 'final Tag tag;'}) => modelFile('''
$tag
final class Tag {
  const Tag({required this.id});

  final int id;
}

@Table()
final class Note {
  const Note({required this.id, required this.tag});

  final int id;
  $field
}
''');

const List<String> _text = ['final String text;'];

final List<_Change> _changes = [
  _Change(
    name: 'a nullable column made required',
    before: _note(fields: ['final String? text;']),
    after: _note(fields: _text),
    refusal: 'the column text of notes_notes becomes required',
  ),
  _Change(
    name: 'a required column made nullable',
    before: _note(fields: _text),
    after: _note(fields: ['final String? text;']),
    refusal: 'the column text of notes_notes becomes nullable',
  ),
  _Change(
    name: 'a change of type',
    before: _note(fields: _text),
    after: _note(fields: ['final int text;']),
    refusal:
        'the column text of notes_notes changes from TEXT (text) to INTEGER '
        '(integer)',
  ),
  _Change(
    name: 'an enum kept by its index instead of its name',
    before: _note(fields: ['final Mood mood;'], before: 'enum Mood { calm, busy }'),
    after: _note(fields: ['@EnumAs.index()\n  final Mood mood;'], before: 'enum Mood { calm, busy }'),
    refusal: 'the column mood of notes_notes changes from TEXT',
  ),
  _Change(
    name: 'a column removed',
    before: _note(fields: ['final String text;', 'final int? count;']),
    after: _note(fields: _text),
    refusal: 'the column count of notes_notes was removed or renamed',
  ),
  _Change(
    name: 'a column renamed by its @ColumnName',
    before: _note(fields: _text),
    after: _note(fields: ["@ColumnName('body')\n  final String text;"]),
    refusal: 'the column text of notes_notes was removed or renamed',
  ),
  _Change(
    name: 'a table renamed by its @Table(name: ...)',
    before: _note(fields: _text),
    after: _note(fields: _text, annotation: "@Table(name: 'memos')"),
    refusal: 'the table notes_notes was removed or renamed',
  ),
  _Change(
    name: 'a table removed',
    before: _related(),
    after: _note(fields: _text),
    refusal: 'the table notes_tags was removed or renamed',
  ),
  _Change(
    name: 'a required column added without default',
    before: _note(fields: _text),
    after: _note(fields: ['final String text;', 'final int count;']),
    refusal: 'the column count of notes_notes is new and required with no default',
  ),
  _Change(
    name: 'a created time added to a table that has rows',
    before: _note(fields: _text),
    after: _note(fields: ['final String text;', '@CreatedAt()\n  final DateTime at;']),
    recorded: ['v2'],
  ),
  _Change(
    name: 'a version added to a table that has rows',
    before: _note(fields: _text),
    after: _note(fields: ['final String text;', '@Version()\n  final int version;']),
    recorded: ['v2'],
  ),
  _Change(
    name: 'a time of the insert given to a nullable column',
    before: _note(fields: ['final DateTime? at;']),
    after: _note(fields: ['@Default.now()\n  final DateTime at;']),
    refusal: 'the column at of notes_notes becomes required',
  ),
  _Change(
    name: '@Unique on a column that may hold the same value twice',
    before: _note(fields: _text),
    after: _note(fields: ['@Unique()\n  final String text;']),
    refusal:
        'the column text of notes_notes becomes unique, which fails on the '
        'rows already stored that hold the same value twice',
  ),
  _Change(
    name: 'a unique group of columns already stored',
    before: _note(fields: ['final String text;', 'final int? count;']),
    after: _note(
      fields: ['final String text;', 'final int? count;'],
      annotation: "@Table(unique: [Index(['text', 'count'])])",
    ),
    refusal: 'unique',
  ),
  _Change(
    name: 'a key generated by SQLite becomes a key the app gives',
    before: _note(fields: _text),
    after: _note(fields: _text, key: '@PrimaryKey()\n  final int id;'),
    refusal: 'notes_notes',
  ),
  _Change(
    name: 'an auto-increment key becomes a row id',
    before: _note(fields: _text),
    after: _note(fields: _text, key: '@PrimaryKey.rowId()\n  final int id;'),
    refusal: 'notes_notes',
  ),
  _Change(
    name: 'another field becomes the key',
    before: _note(fields: ['final String code;']),
    after: _note(fields: ['final int id;'], key: '@PrimaryKey()\n  final String code;'),
    refusal: 'notes_notes',
  ),
  _Change(
    name: 'a table that stops being WITHOUT ROWID',
    before: _note(fields: _text, key: '@PrimaryKey()\n  final String id;', annotation: '@Table(isWithoutRowId: true)'),
    after: _note(fields: _text, key: '@PrimaryKey()\n  final String id;'),
    refusal:
        'the table notes_notes stops being WITHOUT ROWID, which SQLite only '
        'does by copying every row into a new table',
  ),
  _Change(
    name: 'a soft delete turned off',
    before: _note(fields: _text, annotation: '@Table(isSoftDelete: true)'),
    after: _note(fields: _text),
    refusal: 'the column deleted_at of notes_notes was removed or renamed',
  ),
  for (final MapEntry(key: name, value: after) in {
    'the onDelete of the table it refers to': _related(tag: '@Table(onDelete: OnChange.cascade)'),
    'the onDelete of its field': _related(field: '@References(onDelete: OnChange.cascade)\n  final Tag tag;'),
  }.entries)
    _Change(
      name: 'a relation that changes $name',
      before: _related(),
      after: after,
      refusal:
          'the column tag_id of notes_notes changes the row of another table '
          'it refers to',
    ),
  _Change(
    name: 'a key field that starts referring to a table',
    before: _related(field: 'final int tag;'),
    after: _related(field: '@References(table: Tag)\n  final int tag;'),
    refusal: 'the column tag of notes_notes changes the row of another table',
  ),
  _Change(
    name: 'a required column added with a constant default',
    before: _note(fields: _text),
    after: _defaulted(
      model: _note(fields: ['final String text;', 'final int count;']),
      field: 'count',
      value: '3',
    ),
    recorded: ['v2'],
  ),
  _Change(
    name: 'an index added',
    before: _note(fields: _text),
    after: _note(fields: ['@Indexed()\n  final String text;']),
    recorded: ['v2'],
  ),
  _Change(
    name: 'a soft delete turned on',
    before: _note(fields: _text),
    after: _note(fields: _text, annotation: '@Table(isSoftDelete: true)'),
    recorded: ['v2'],
  ),
  _Change(
    name: 'a search turned off',
    before: _note(fields: ['@Searchable()\n  final String text;']),
    after: _note(fields: _text),
    recorded: ['v2'],
  ),
  for (final MapEntry(key: name, value: pair) in {
    'a default changed': [
      _defaulted(
        model: _note(fields: ['final int count;']),
        field: 'count',
        value: '1',
      ),
      _defaulted(
        model: _note(fields: ['final int count;']),
        field: 'count',
        value: '2',
      ),
    ],
    'a default removed': [
      _defaulted(
        model: _note(fields: ['final int count;']),
        field: 'count',
        value: '1',
      ),
      _note(fields: ['final int count;']),
    ],
  }.entries)
    _Change(name: name, before: pair.first, after: pair.last, recorded: const ['v2']),
  for (final MapEntry(key: name, value: pair) in {
    'an expiry turned on': [
      _note(fields: ['@CreatedAt()\n  final DateTime at;']),
      _note(fields: ['@CreatedAt()\n  final DateTime at;'], annotation: '@Table(expiresAfter: Duration(days: 1))'),
    ],
    'a rule added': [
      _note(fields: _text),
      _note(fields: ['@TextLength(min: 1, max: 3)\n  final String text;']),
    ],
    'a model renamed that keeps its table': [
      _note(fields: _text),
      _note(fields: _text, annotation: "@Table(name: 'notes')").replaceAll('Note', 'Memo'),
    ],
    'a value removed from an enum': [
      _note(fields: ['final Mood mood;'], before: 'enum Mood { calm, busy }'),
      _note(fields: ['final Mood mood;'], before: 'enum Mood { calm }'),
    ],
    'a converter that stores what the column already holds': [
      _note(fields: ['final int? span;']),
      _note(
        fields: ['@Convert(Millis())\n  final Duration? span;'],
        before: '''
final class Millis extends ColumnConverter<Duration, int> {
  const Millis();

  @override
  Duration fromSql(int value) => Duration(milliseconds: value);

  @override
  int toSql(Duration value) => value.inMilliseconds;
}''',
      ),
    ],
  }.entries)
    _Change(name: name, before: pair.first, after: pair.last),
];

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  group('a change of the models after version 1', () {
    for (var index = 0; index < _changes.length; index++) {
      final change = _changes[index];
      final verdict = change.refusal == null
          ? (change.recorded.isEmpty ? 'records nothing' : 'is recorded')
          : 'is refused with the step to write';
      test('${change.name} $verdict', () async {
        // Arrange
        final scenario = 'change_$index';
        final first = await fixture.build(scenario: scenario, files: {'note.dart': change.before});

        // Act
        final outcome = await fixture.build(scenario: scenario, files: {'note.dart': change.after});

        // Assert
        expect(first.error, isNull, reason: '$first');
        if (change.refusal case final refusal?) {
          expect(
            outcome.error,
            allOf(
              contains('in a way the builder does not migrate on its own'),
              contains(refusal),
              contains('@MigrationStep(2)'),
            ),
          );
          return;
        }
        expect(outcome.error, isNull, reason: '$outcome');
        expect(outcome.compileErrors, isEmpty, reason: '$outcome');
        expect(outcome.recorded, change.recorded);
      });
    }
  });

  test('a soft delete turned on keeps the rows stored, none of them in the '
      'trash', () async {
    // Arrange
    await fixture.build(
      scenario: 'trash_on',
      files: {'note.dart': _note(fields: _text)},
    );
    final outcome = await fixture.build(
      scenario: 'trash_on',
      files: {'note.dart': _note(fields: _text, annotation: '@Table(isSoftDelete: true)')},
    );
    final database = replayed(history: outcome.history!, version: 1);
    addTearDown(database.close);
    database.execute("INSERT INTO notes_notes (text) VALUES ('kept')");

    // Act
    replayOn(database: database, history: outcome.history!, from: 1, to: 2);

    // Assert
    expect(database.select('SELECT text, deleted_at FROM notes_notes').single, {'text': 'kept', 'deleted_at': null});
  });

  test('a step written by hand and a seed of the same version are recorded '
      'together, the seed run after the last step', () async {
    // Arrange
    await fixture.build(
      scenario: 'step_and_seed',
      files: {'note.dart': _note(fields: _text)},
    );
    const more = '''
import 'package:fiber_database/fiber_database.dart';
import 'package:sqlite3/common.dart';

import 'database.tables.g.dart';

@MigrationStep(2)
void addCount(CommonDatabase database) =>
    database.execute('ALTER TABLE notes_notes ADD COLUMN count INTEGER NOT NULL DEFAULT 0');

@Seed(2)
List<NoteDraft> firstNotes() => const [NoteDraft(text: 'hello', count: 1)];
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'step_and_seed',
      files: {
        'note.dart': _note(fields: ['final String text;', 'final int count;']),
        'more.dart': more,
      },
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(outcome.recorded, ['v2']);
    expect(outcome.history!.versions.last.seeds, ['firstNotes']);
    expect(
      outcome.code,
      allOf(
        matches(
          RegExp(
            r'seeded\(\s*step: db\.DatabaseMigration\.code\(addCount\),\s*'
            r'seeds: _seedsOf2,?\s*\)',
          ),
        ),
        matches(
          RegExp(
            r'void _seedsOf2\(sql\.CommonDatabase database\) \{\s*'
            r'db\.seedRows\(\s*database: database,\s*shape: _noteShape,\s*'
            r'drafts: firstNotes\(\),?\s*\);\s*\}',
          ),
        ),
      ),
    );
  });
}
