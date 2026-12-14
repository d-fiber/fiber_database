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

  Map<String, String> files({required String scenario, required String model}) => {'note.dart': modelFile(model)};

  test('a String key the app gives makes the model its own draft', () async {
    // Arrange
    const model = '''
@Table()
final class Note {
  const Note({required this.id, required this.text});

  final String id;
  final String text;
}
''';
    const usage = '''
import 'package:app/string_key/database.tables.g.dart';
import 'package:app/string_key/note.dart';
import 'package:fiber_database/fiber_database.dart';

void use(NotesTables database) {
  final TableClient<Note, String, NoteWhere, NoteUpdates, Note> notes =
      database.notes;
  notes.insert(const Note(id: '', text: 'a'));
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'string_key',
      files: files(scenario: 'string_key', model: model),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(outcome.code, isNot(contains('class NoteDraft')));
  });

  test('a reference to its own table and a cycle of references '
      'compile', () async {
    // Arrange
    final scenario = {
      'node.dart': modelFile('''
@Table()
final class Node {
  const Node({required this.id, this.parentId, this.leafId});

  final int id;

  @References(table: Node, onDelete: OnChange.cascade)
  final int? parentId;

  @References(table: Leaf)
  final int? leafId;
}

@Table()
final class Leaf {
  const Leaf({required this.id, this.nodeId});

  final int id;

  @References(table: Node, onDelete: OnChange.setNull)
  final int? nodeId;
}
'''),
    };

    // Act
    final outcome = await fixture.build(scenario: 'cycle', files: scenario);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    database
      ..execute('INSERT INTO notes_nodes (parent_id) VALUES (NULL)')
      ..execute('INSERT INTO notes_nodes (parent_id) VALUES (1)')
      ..execute('INSERT INTO notes_leafs (node_id) VALUES (2)')
      ..execute('DELETE FROM notes_nodes WHERE id = 1');
    expect(database.select('SELECT node_id FROM notes_leafs').single['node_id'], isNull);
  });

  test('a reference to a class that is no table is refused', () async {
    // Arrange
    const model = '''
final class Folder {}

@Table()
final class Note {
  const Note({required this.id, this.folderId});

  final int id;

  @References(table: Folder)
  final int? folderId;
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'no_table',
      files: files(scenario: 'no_table', model: model),
    );

    // Assert
    expect(outcome.error, contains('refers to Folder, which is no @Table class'));
  });

  test('a reference that sets null on a required field is refused', () async {
    // Arrange
    const model = '''
@Table()
final class Note {
  const Note({required this.id, required this.parentId});

  final int id;

  @References(table: Note, onDelete: OnChange.setNull)
  final int parentId;
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'set_null',
      files: files(scenario: 'set_null', model: model),
    );

    // Assert
    expect(
      outcome.error,
      allOf(contains('The field "parentId" of Note'), contains('OnChange.setNull'), contains('int?')),
    );
  });

  test('an index on the key, or on a unique column, is refused', () async {
    // Arrange
    const key = '''
@Table()
final class Note {
  const Note({required this.id});

  @PrimaryKey.autoIncrement()
  @Indexed()
  final int id;
}
''';
    const unique = '''
@Table()
final class Note {
  const Note({required this.id, required this.slug});

  final int id;

  @Unique()
  @Indexed()
  final String slug;
}
''';

    // Act
    final onKey = await fixture.build(
      scenario: 'index_key',
      files: files(scenario: 'index_key', model: key),
    );
    final onUnique = await fixture.build(
      scenario: 'index_unique',
      files: files(scenario: 'index_unique', model: unique),
    );

    // Assert
    expect(onKey.error, contains('The key "id" of Note is already indexed'));
    expect(onUnique.error, contains('The field "slug" of Note is unique, so already indexed'));
  });

  test('a class that cannot be built back from a row is refused', () async {
    // Arrange
    final shapes = {
      'abstract': '''
@Table()
abstract final class Note {
  const Note({required this.id});

  final int id;
}
''',
      'sealed': '''
@Table()
sealed class Note {
  const Note({required this.id});

  final int id;
}
''',
      'named_only': '''
@Table()
final class Note {
  const Note.make({required this.id});

  final int id;
}
''',
      'late': '''
@Table()
final class Note {
  Note({required this.id});

  @PrimaryKey.autoIncrement()
  late final int id;
}
''',
      'initialized': '''
@Table()
final class Note {
  const Note({required this.id});

  final int id;

  final int views = 0;
}
''',
      'inherited': '''
base class Base {
  const Base({required this.id});

  final int id;
}

@Table()
final class Note extends Base {
  const Note({required super.id, required this.text});

  final String text;
}
''',
    };

    // Act
    final errors = {
      for (final MapEntry(:key, :value) in shapes.entries)
        key: (await fixture.build(
          scenario: 'shape_$key',
          files: files(scenario: 'shape_$key', model: value),
        )).error,
    };

    // Assert
    expect(errors['abstract'], contains('Note is abstract'));
    expect(errors['sealed'], contains('Note is abstract'));
    expect(errors['named_only'], contains('a public unnamed constructor'));
    expect(errors['late'], contains('is not final'));
    expect(errors['initialized'], contains('is not a named parameter'));
    expect(errors['inherited'], contains('Note has no key'));
  });
}
