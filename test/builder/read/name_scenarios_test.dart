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

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  Map<String, String> notes({required String scenario, required List<String> fields}) => {
    'note.dart': simpleModel(className: 'Note', fields: fields),
  };

  test('fields named after SQL words are quoted everywhere', () async {
    // Arrange
    final words = [
      'order', 'group', 'select', 'index', 'from', 'where', 'table', //
      'limit', 'offset', 'primary', 'key', 'check', 'unique', 'join',
    ];
    final fields = words.map((word) => '@Indexed()\n  final String? $word;').toList();
    const usage = '''
import 'package:app/sql_words/database.tables.g.dart';

void use(NotesTables database) {
  database.notes
      .where((o) => o.order.eq('a')..group.isNull()..select.startsWith('b')
        ..index.isIn(['c'])..where.containsIgnoringCase('d'))
      .order(column: (o) => o.from)
      .update((o) => o.table('e')..limit(null));
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'sql_words',
      files: notes(scenario: 'sql_words', fields: fields),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    database.execute('INSERT INTO notes_notes ("order", "group", "select") VALUES (?, ?, ?)', ['a', null, 'b']);
    expect(database.select('SELECT "order", "select" FROM notes_notes').single['select'], 'b');
  });

  test('fields named after the words Dart keeps for itself compile', () async {
    // Arrange
    final words = [
      'required', 'late', 'get', 'set', 'operator', 'factory', 'async', //
      'await', 'yield', 'sync', 'on', 'show', 'hide', 'type', 'external',
      'covariant', 'extension', 'mixin', 'interface', 'base', 'sealed',
      'when', 'of', 'native', 'abstract', 'static', 'import', 'export',
      'library', 'part', 'deferred', 'implements', 'typedef', 'augment',
    ];
    final fields = words.map((word) => 'final int? $word;').toList();
    const usage = '''
import 'package:app/dart_words/database.tables.g.dart';

void use(NotesTables database) {
  database.notes
      .where((o) => o.required.eq(1)..late.isNull()..get.gt(2)..await.lt(3))
      .update((o) => o.set(1)..incrementYield(1)..operator(null));
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'dart_words',
      files: notes(scenario: 'dart_words', fields: fields),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
  });

  test('fields named after the names the generated code uses compile', () async {
    // Arrange
    final fields = [
      'final int? row;',
      'final int? value;',
      'final int? by;',
      'final int? name;',
      'final int? lease;',
      'final int? database;',
    ];
    const usage = '''
import 'package:app/generated_words/database.tables.g.dart';

void use(NotesTables database) {
  database.notes
      .where((o) => o.row.isNull()..value.gt(2)..by.lt(3)..name.eq(1))
      .update((o) => o.lease(1)..incrementRow(1)..value(null)..incrementBy(2));
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'generated_words',
      files: notes(scenario: 'generated_words', fields: fields),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
  });

  test('a field named db, the prefix of the generated imports, is '
      'refused', () async {
    // Arrange
    final files = notes(scenario: 'db_field', fields: ['final int? db;']);

    // Act
    final outcome = await fixture.build(scenario: 'db_field', files: files);

    // Assert
    expect(
      outcome.error,
      allOf(
        contains(
          'The field "db" of Note takes a name the generated typed '
          'columns use',
        ),
        contains("@ColumnName('db')"),
      ),
    );
  });

  test('very long names give a table, columns and indexes SQLite '
      'takes', () async {
    // Arrange
    final long = 'a${'b' * 300}';
    final files = {
      'note.dart': simpleModel(
        className: 'Note',
        fields: ['@Unique()\n  final String? $long;'],
        annotation: "@Table(name: '${'t' * 300}')",
      ),
    };

    // Act
    final outcome = await fixture.build(scenario: 'long_names', files: files);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    expect(schemaOf(database: database), contains(startsWith('  column $long TEXT')));
  });

  test('two fields that give the same snake_case column are refused', () async {
    // Arrange
    final files = notes(scenario: 'snake', fields: ['final int? userId;', 'final int? user_id;']);

    // Act
    final outcome = await fixture.build(scenario: 'snake', files: files);

    // Assert
    expect(outcome.error, contains('Two fields of Note have the column "user_id"'));
  });

  test('a model named after a generated class of another model is '
      'refused', () async {
    // Arrange
    final files = {
      'note.dart': simpleModel(className: 'Note', fields: ['final String text;']),
      'note_where.dart': simpleModel(className: 'NoteWhere', fields: ['final String text;']),
    };

    // Act
    final outcome = await fixture.build(scenario: 'generated_name', files: files);

    // Assert
    expect(outcome.error, allOf(contains('NoteWhere'), contains('the typed columns of Note'), contains('rename')));
  });

  test('a model named after the generated classes of its module is '
      'refused', () async {
    // Arrange
    final files = {
      'notes_database.dart': simpleModel(className: 'NotesTables', fields: ['final String text;']),
    };

    // Act
    final outcome = await fixture.build(scenario: 'module_name', files: files);

    // Assert
    expect(outcome.error, allOf(contains('NotesTables'), contains('the tables of the package')));
  });

  test('two models whose tables would have the same getter are '
      'refused', () async {
    // Arrange
    final files = {
      'box.dart': simpleModel(className: 'Box', fields: ['final String text;']),
      'boxe.dart': simpleModel(className: 'Boxe', fields: ['final String text;']),
    };

    // Act
    final outcome = await fixture.build(scenario: 'getters', files: files);

    // Assert
    expect(outcome.error, allOf(contains('boxes'), contains('Box')));
  });

  test('two indexes with one name are refused', () async {
    // Arrange
    final files = {
      'a.dart': simpleModel(
        className: 'A',
        fields: ['@Indexed()\n  final String? bC;'],
        annotation: "@Table(name: 'a')",
      ),
      'ab.dart': simpleModel(
        className: 'AB',
        fields: ['@Indexed()\n  final String? c;'],
        annotation: "@Table(name: 'a_b')",
      ),
    };

    // Act
    final outcome = await fixture.build(scenario: 'index_names', files: files);

    // Assert
    expect(outcome.error, contains('notes_a_b_c_index'));
  });

  test('two models with one table name are refused', () async {
    // Arrange
    final files = {
      'note.dart': simpleModel(className: 'Note', fields: ['final String text;'], annotation: "@Table(name: 'items')"),
      'tag.dart': simpleModel(className: 'Tag', fields: ['final String text;'], annotation: "@Table(name: 'items')"),
    };

    // Act
    final outcome = await fixture.build(scenario: 'same_table', files: files);

    // Assert
    expect(outcome.error, contains('The tables of Note and Tag would both be NotesTables.items'));
  });

  test('a package with no model writes no table', () async {
    // Arrange
    final files = {'other.dart': 'final class Other {}\n'};

    // Act
    final outcome = await fixture.build(scenario: 'empty', files: files);

    // Assert
    expect(outcome.error, isNull);
    expect(outcome.code, isEmpty);
    expect(outcome.history, isNull);
  });

  test('models spread over several libraries, one of them in a part, '
      'compile', () async {
    // Arrange
    final files = {
      'models/note.dart': '''
import 'package:fiber_database/fiber_database.dart';

part 'tag.dart';

@Table()
final class Note {
  const Note({required this.id, required this.text});

  final int id;
  final String text;
}
''',
      'models/tag.dart': '''
part of 'note.dart';

@Table()
final class Tag {
  const Tag({required this.id, this.noteId});

  final int id;

  @References(table: Note)
  final int? noteId;
}
''',
      'other/folder.dart': simpleModel(className: 'Folder', fields: ['final String name;']),
    };

    // Act
    final outcome = await fixture.build(scenario: 'spread', files: files);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
  });

  test('two types of one name from two libraries are refused', () async {
    // Arrange
    final files = {
      'a/mood.dart': 'enum Mood { calm }',
      'b/mood.dart': 'enum Mood { busy }',
      'note.dart': '''
import 'package:app/same_type/a/mood.dart';
import 'package:fiber_database/fiber_database.dart';

@Table()
final class Note {
  const Note({required this.id, required this.mood});

  final int id;
  final Mood mood;
}
''',
      'tag.dart': '''
import 'package:app/same_type/b/mood.dart';
import 'package:fiber_database/fiber_database.dart';

@Table()
final class Tag {
  const Tag({required this.id, required this.mood});

  final int id;
  final Mood mood;
}
''',
    };

    // Act
    final outcome = await fixture.build(scenario: 'same_type', files: files);

    // Assert
    expect(outcome.error, allOf(contains('Mood'), contains('a/mood.dart'), contains('b/mood.dart')));
  });
}
