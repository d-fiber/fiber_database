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

import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

/// One misuse of a new annotation, and what its refusal says.
final class _Refusal {
  final String name;
  final String source;
  final String message;

  const _Refusal({required this.name, required this.source, required this.message});
}

String _note({required String fields, String annotation = '@Table()'}) =>
    simpleModel(className: 'Note', fields: [fields], annotation: annotation);

const String _tag = '''
@Table()
final class Tag {
  const Tag({required this.id, required this.label});

  final int id;
  final String label;
}
''';

String _queries(String body) =>
    '''
import 'package:fiber_database/fiber_database.dart';

abstract interface class NoteQueries {
  $body
}
''';

final List<_Refusal> _refusals = [
  _Refusal(
    name: 'uuid on an int',
    source: _note(fields: 'final String text;').replaceFirst('final int id;', '@PrimaryKey.uuid()\n  final int id;'),
    message: '@PrimaryKey.uuid() gives a text',
  ),
  _Refusal(
    name: 'auto increment on a String',
    source: simpleModel(
      className: 'Note',
      fields: ['final String text;'],
      key: '@PrimaryKey.autoIncrement()\n  final String id;',
    ),
    message: 'SQLite only gives int keys',
  ),
  _Refusal(
    name: 'a created time of the wrong type',
    source: _note(fields: '@CreatedAt()\n  final String at;'),
    message: 'is @CreatedAt() but a String',
  ),
  _Refusal(
    name: 'both times on one field',
    source: _note(fields: '@CreatedAt()\n  @UpdatedAt()\n  final DateTime at;'),
    message: 'is both @CreatedAt() and @UpdatedAt()',
  ),
  _Refusal(
    name: 'two created times',
    source: simpleModel(
      className: 'Note',
      fields: ['@CreatedAt()\n  final DateTime a;', '@CreatedAt()\n  final DateTime b;'],
    ),
    message: 'has 2 @CreatedAt() fields',
  ),
  _Refusal(
    name: 'a version of the wrong type',
    source: _note(fields: '@Version()\n  final int? version;'),
    message: 'is @Version() but a int?',
  ),
  _Refusal(
    name: 'two versions',
    source: simpleModel(className: 'Note', fields: ['@Version()\n  final int a;', '@Version()\n  final int b;']),
    message: 'has 2 @Version() fields',
  ),
  _Refusal(
    name: 'an expiry without created time',
    source: _note(fields: 'final String text;', annotation: '@Table(expiresAfter: Duration(days: 1))'),
    message: 'but no @CreatedAt() field',
  ),
  _Refusal(
    name: 'an expiry of no time',
    source: simpleModel(
      className: 'Note',
      fields: ['@CreatedAt()\n  final DateTime at;'],
      annotation: '@Table(expiresAfter: Duration.zero)',
    ),
    message: 'which would hide every row',
  ),
  _Refusal(
    name: 'a search on a String key',
    source: simpleModel(className: 'Note', fields: ['@Searchable()\n  final String text;'], key: 'final String id;'),
    message: 'its key is not one int',
  ),
  _Refusal(
    name: 'a search on a number',
    source: _note(fields: '@Searchable()\n  final int count;'),
    message: 'is @Searchable() but a int',
  ),
  _Refusal(
    name: 'a length on a number',
    source: _note(fields: '@TextLength(max: 3)\n  final int count;'),
    message: 'which @TextLength does not check',
  ),
  _Refusal(
    name: 'a range on a text',
    source: _note(fields: '@Range(min: 1)\n  final String text;'),
    message: 'which @Range does not check',
  ),
  _Refusal(
    name: 'an empty range',
    source: _note(fields: '@Range()\n  final int count;'),
    message: 'a @Range without min nor max',
  ),
  _Refusal(
    name: 'a length no text follows',
    source: _note(fields: '@TextLength(min: 5, max: 2)\n  final String text;'),
    message: 'which no text follows',
  ),
  _Refusal(
    name: 'a pattern that is no regular expression',
    source: _note(fields: "@Matches('[a-')\n  final String text;"),
    message: 'which is no regular expression',
  ),
  _Refusal(
    name: 'a default twice',
    source: modelFile('''
@Table()
final class Note {
  const Note({required this.id, this.count = 1});

  final int id;

  @Default.value(2)
  final int count;
}
'''),
    message: 'both a default in its constructor and a @Default',
  ),
  _Refusal(
    name: 'a default of now on a nullable time',
    source: _note(fields: '@Default.now()\n  final DateTime? at;'),
    message: 'is @Default.now() but a DateTime?',
  ),
  _Refusal(
    name: 'a default of the wrong type',
    source: _note(fields: "@Default.value('x')\n  final int count;"),
    message: 'has a default value the generated draft cannot copy',
  ),
  _Refusal(
    name: 'an enum by index on a text',
    source: _note(fields: '@EnumAs.index()\n  final String text;'),
    message: 'which is no enum',
  ),
  _Refusal(
    name: 'a composite key naming no field',
    source: _note(fields: 'final String text;', annotation: "@Table(primaryKey: ['id', 'nope'])"),
    message: 'names "nope", which is no field of Note',
  ),
  _Refusal(
    name: 'a composite key of one field',
    source: _note(fields: 'final String text;', annotation: "@Table(primaryKey: ['id'])"),
    message: 'names one field',
  ),
  _Refusal(
    name: 'a composite key of a nullable field',
    source: _note(fields: 'final String? text;', annotation: "@Table(primaryKey: ['id', 'text'])"),
    message: 'is a String?: a key is an int, a String, an enum',
  ),
  _Refusal(
    name: 'an index of an unknown field',
    source: _note(fields: 'final String text;', annotation: "@Table(indexes: [Index(['text', 'nope'])])"),
    message: 'names "nope", which is no field of Note',
  ),
  _Refusal(
    name: 'an index of one field',
    source: _note(fields: 'final String text;', annotation: "@Table(unique: [Index(['text'])])"),
    message: 'an index of one field is @Indexed() or @Unique()',
  ),
  _Refusal(
    name: 'a soft delete over a column named deleted_at',
    source: _note(fields: 'final DateTime? deletedAt;', annotation: '@Table(isSoftDelete: true)'),
    message: 'the hidden column of the deleted rows',
  ),
  _Refusal(
    name: 'a table on a relation',
    source: modelFile('''
$_tag
@Table()
final class Note {
  const Note({required this.id, required this.tag});

  final int id;

  @References(table: Tag)
  final Tag tag;
}
'''),
    message: 'write @References(onDelete: ...) without table',
  ),
  _Refusal(
    name: 'a per-field setNull on a relation that cannot hold null',
    source: modelFile('''
$_tag
@Table()
final class Note {
  const Note({required this.id, required this.tag});

  final int id;

  @References(onDelete: OnChange.setNull)
  final Tag tag;
}
'''),
    message: 'but cannot hold null',
  ),
  _Refusal(
    name: 'a relation to a model of several key columns',
    source: modelFile('''
@Table(primaryKey: ['a', 'b'])
final class Pair {
  const Pair({required this.a, required this.b});

  final int a;
  final int b;
}

@Table()
final class Note {
  const Note({required this.id, required this.pair});

  final int id;
  final Pair pair;
}
'''),
    message: 'whose key holds several columns',
  ),
  _Refusal(
    name: 'a Ref of a class that is no table',
    source: modelFile('''
final class Plain {
  const Plain();
}

@Table()
final class Note {
  const Note({required this.id, this.plain});

  final int id;
  final Ref<Plain>? plain;
}
'''),
    message: 'a Ref names a @Table model',
  ),
  _Refusal(
    name: 'a converter of another type',
    source: _note(fields: '@Convert(UriConverter())\n  final DateTime at;'),
    message: 'converts a Uri',
  ),
  _Refusal(
    name: 'a table without row id on an int key',
    source: _note(fields: 'final String text;', annotation: '@Table(isWithoutRowId: true)'),
    message: 'which already is the row id of SQLite',
  ),
  _Refusal(
    name: 'a nullable enum key',
    source: simpleModel(
      className: 'Note',
      fields: ['final String text;'],
      key: '@PrimaryKey()\n  final Mood? id;',
    ).replaceFirst('@Table()', 'enum Mood { calm, busy }\n\n@Table()'),
    message: 'a key is an int, a String, an enum',
  ),
  _Refusal(
    name: 'a related row to a model whose key is an enum',
    source: modelFile('''
enum Mood { calm, busy }

@Table()
final class Feeling {
  const Feeling({required this.mood});

  @PrimaryKey()
  final Mood mood;
}

@Table()
final class Note {
  const Note({required this.id, required this.feeling});

  final int id;
  final Feeling feeling;
}
'''),
    message: 'whose key is the enum Mood',
  ),
  _Refusal(
    name: 'a default in the constructor of a converted field',
    source: modelFile('''
@Table()
final class Note {
  const Note({required this.id, this.link = 0});

  final int id;

  @Convert(TwiceConverter())
  final int link;
}

final class TwiceConverter extends ColumnConverter<int, int> {
  const TwiceConverter();

  @override
  int toSql(int value) => value * 2;

  @override
  int fromSql(int value) => value ~/ 2;
}
'''),
    message: 'give the value it is stored as with @Default.stored',
  ),
  _Refusal(
    name: 'a stored default without a default in the constructor',
    source: _note(fields: "@Convert(UriConverter())\n  @Default.stored('')\n  final Uri link;"),
    message: 'its constructor parameter has no default',
  ),
  _Refusal(
    name: 'a stored default on a field without converter',
    source: _note(fields: '@Default.stored(0)\n  final int count;'),
    message: 'gives the stored value of a @Convert field',
  ),
  _Refusal(
    name: 'a renamed name that is no SQL name',
    source: _note(fields: "@RenamedFrom('Not a name')\n  final String text;"),
    message: 'which is not lowercase letters',
  ),
];

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  group('models', () {
    for (var index = 0; index < _refusals.length; index++) {
      final refusal = _refusals[index];
      test('${refusal.name} is refused', () async {
        // Arrange
        final files = {'note.dart': refusal.source};

        // Act
        final outcome = await fixture.build(scenario: 'refusal_$index', files: files);

        // Assert
        expect(outcome.error, contains(refusal.message), reason: '$outcome');
      });
    }
  });

  group('statements', () {
    Future<String?> refusalOf({required String scenario, required String queries}) async => (await fixture.build(
      scenario: scenario,
      files: {
        'note.dart': _note(fields: 'final String text;'),
        'queries.dart': queries,
      },
    )).error;

    test('a statement that binds no parameter of the method is refused', () async {
      // Arrange
      final queries = _queries("@SqlQuery('SELECT text FROM notes_notes WHERE id = :id')\n  List<String> texts();");

      // Act
      final error = await refusalOf(scenario: 'query_unbound', queries: queries);

      // Assert
      expect(error, contains('binds :id, which is no parameter'));
    });

    test('a parameter the statement never binds is refused', () async {
      // Arrange
      final queries = _queries("@SqlQuery('SELECT text FROM notes_notes')\n  List<String> texts(int id);");

      // Act
      final error = await refusalOf(scenario: 'query_unused', queries: queries);

      // Assert
      expect(error, contains('which the statement never binds'));
    });

    test('an optional parameter is refused', () async {
      // Arrange
      final queries = _queries(
        "@SqlQuery('SELECT text FROM notes_notes WHERE id = :id')\n  List<String> texts([int id = 0]);",
      );

      // Act
      final error = await refusalOf(scenario: 'query_optional', queries: queries);

      // Assert
      expect(error, contains('which is optional'));
    });

    test('a write is refused', () async {
      // Arrange
      final queries = _queries("@SqlQuery('DELETE FROM notes_notes')\n  List<String> wipe();");

      // Act
      final error = await refusalOf(scenario: 'query_write', queries: queries);

      // Assert
      expect(error, contains('is not a SELECT'));
    });

    test('a statement that does not compile is refused with the message of '
        'SQLite', () async {
      // Arrange
      final queries = _queries("@SqlQuery('SELECT nope FROM notes_notes')\n  List<String> texts();");

      // Act
      final error = await refusalOf(scenario: 'query_broken', queries: queries);

      // Assert
      expect(error, contains('no such column: nope'));
    });

    test('a row of one value from two columns is refused', () async {
      // Arrange
      final queries = _queries("@SqlQuery('SELECT id, text FROM notes_notes')\n  List<String> texts();");

      // Act
      final error = await refusalOf(scenario: 'query_columns', queries: queries);

      // Assert
      expect(error, contains('gives 2 columns'));
    });

    test('a statement that answers an Observable is refused, and points to a '
        'Stream', () async {
      // Arrange
      final queries = _queries("@SqlQuery('SELECT text FROM notes_notes')\n  Observable<List<String>> texts();");

      // Act
      final error = await refusalOf(scenario: 'query_observable', queries: queries);

      // Assert
      expect(error, contains('or a Stream of a List'));
    });

    test('a statement that binds a limit, an offset and an arithmetic is '
        'built', () async {
      // Arrange
      final queries = _queries(
        "@SqlQuery('SELECT text FROM notes_notes ORDER BY id * :factor "
        "LIMIT :count OFFSET :skip')\n  List<String> texts({required int count, "
        'required int skip, required int factor});',
      );

      // Act
      final error = await refusalOf(scenario: 'query_limit', queries: queries);

      // Assert
      expect(error, isNull);
    });

    test('a class of statements that is not an abstract interface is '
        'refused', () async {
      // Arrange
      const queries = '''
import 'package:fiber_database/fiber_database.dart';

abstract class NoteQueries {
  @SqlQuery('SELECT text FROM notes_notes')
  List<String> texts();
}
''';

      // Act
      final error = await refusalOf(scenario: 'query_class', queries: queries);

      // Assert
      expect(error, contains('write abstract interface class NoteQueries'));
    });

    test('a seed of a table that has no such draft is refused', () async {
      // Arrange
      const seed = '''
import 'package:fiber_database/fiber_database.dart';

@Seed(1)
List<String> texts() => const [];
''';

      // Act
      final error = await refusalOf(scenario: 'seed_type', queries: seed);

      // Assert
      expect(error, contains('answers a List<String>'));
    });

    test('a seed too far ahead is refused', () async {
      // Arrange
      const seed = '''
import 'package:fiber_database/fiber_database.dart';

import 'database.tables.g.dart';

@Seed(3)
List<NoteDraft> notes() => const [];
''';

      // Act
      final error = await refusalOf(scenario: 'seed_far', queries: seed);

      // Assert
      expect(error, contains('give it the version 1'));
    });
  });

  test('every new annotation, used as meant, compiles with its usage', () async {
    // Arrange
    const usage = '''
import 'package:fiber_database/fiber_database.dart';

import 'database.tables.g.dart';
import 'note.dart';

Future<void> use(NotesTables db) async {
  final draft = NoteDraft(title: 'a', parent: null);
  final note = db.notes.insert(draft).orThrow();
  db.notes.unique((o) => [o.title]).save(draft);
  db.notes.search('a').limit(1).get();
  db.notes.notesAsParentOf(note).get();
  db.notes.all.including((o) => o.notesAsParent).get();
  note.parent?.get(db);
  db.notes.key(note.id).restore();
  db.notes.key(note.id).purge();
  note.copyWith(parent: () => null);
  db.notes.groupBy((o) => o.stars).count().get();
  db.notes.all.page(const TablePageRequest(size: 2));
  db.notes.trashed.get();
}
''';
    final model = modelFile('''
@Table(isSoftDelete: true, indexes: [Index(['title', 'stars'])])
final class Note {
  const Note({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.parent,
    this.stars = 0,
  });

  @PrimaryKey.autoIncrement()
  final int id;

  @Searchable()
  @Unique()
  @TextLength(min: 1)
  final String title;

  @CreatedAt()
  final DateTime createdAt;

  @UpdatedAt()
  final DateTime updatedAt;

  @Version()
  final int version;

  final Ref<Note>? parent;

  @Range(min: 0, max: 5)
  final int stars;
}
''');

    // Act
    final outcome = await fixture.build(scenario: 'everything', files: {'note.dart': model}, usage: usage);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
  });
}
