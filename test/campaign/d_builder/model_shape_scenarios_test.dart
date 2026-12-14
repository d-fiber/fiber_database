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

/// A model shape and what the builder says of it.
final class _Shape {
  final String name;
  final String source;
  final String message;

  const _Shape({required this.name, required this.source, required this.message});
}

/// A model `Note` with the key `final int id;` and [body] in its class,
/// its constructor taking [parameters].
String _note({required String parameters, required String body, String annotation = '@Table()', String before = ''}) =>
    modelFile('''
$before

$annotation
final class Note {
  const Note({required this.id, $parameters});

  final int id;
  $body
}
''');

const String _tag = '''
@Table()
final class Tag {
  const Tag({required this.id});

  final int id;
}
''';

String _converter({required String name, required String types}) =>
    '''
final class $name extends ColumnConverter<$types> {
  const $name();

  @override
  String fromSql(Object? value) => '\$value';

  @override
  Never toSql(Object? value) => throw UnimplementedError();
}
''';

final List<_Shape> _refused = [
  _Shape(
    name: 'an abstract final class',
    source: modelFile(
      '@Table()\nabstract final class Note {\n  const Note({required '
      'this.id});\n\n  final int id;\n}\n',
    ),
    message: 'Note is abstract',
  ),
  _Shape(
    name: 'a sealed class',
    source: modelFile(
      '@Table()\nsealed class Note {\n  const Note({required this.id});\n\n'
      '  final int id;\n}\n',
    ),
    message: 'Note is abstract',
  ),
  for (final modifier in ['base', 'interface', 'mixin'])
    _Shape(
      name: 'a $modifier class',
      source: modelFile('@Table()\n$modifier class Note {\n  final int id = 0;\n}\n'),
      message: 'Note is not final, so a subclass could add fields',
    ),
  _Shape(
    name: 'a key that is a getter',
    source: modelFile(
      '@Table()\nfinal class Note {\n  const Note({required this.text});\n\n'
      '  final String text;\n\n  int get id => 1;\n}\n',
    ),
    message: 'Note has no key: a @Table model holds a field named id',
  ),
  _Shape(
    name: 'a key of several fields naming a getter',
    source: modelFile(
      "@Table(primaryKey: ['a', 'b'])\nfinal class Note {\n  const "
      'Note({required this.a});\n\n  final int a;\n\n  int get b => 1;\n}\n',
    ),
    message: 'names "b", which is no field of Note',
  ),
  _Shape(
    name: 'a private field',
    source: _note(
      parameters: 'required int secret',
      body: 'final int _secret;\n\n  int get secret => _secret;',
    ).replaceFirst('required int secret});', 'required int secret})\n    : _secret = secret;'),
    message:
        'The field "_secret" of Note is private, so the generated code, a '
        'library of its own, could not read it',
  ),
  _Shape(
    name: 'a named constructor alone',
    source: modelFile(
      '@Table()\nfinal class Note {\n  const Note.of({required this.id});\n\n'
      '  final int id;\n}\n',
    ),
    message: 'Note needs a public unnamed constructor',
  ),
  _Shape(
    name: 'an optional positional parameter',
    source: modelFile(
      '@Table()\nfinal class Note {\n  const Note([this.id = 0]);\n\n'
      '  final int id;\n}\n',
    ),
    message: 'is not a named parameter of the constructor',
  ),
  _Shape(
    name: r'a field holding a $',
    source: _note(parameters: r'required this.a$b', body: r'final String a$b;'),
    message: r"has the column name 'a$b', which is not lowercase letters",
  ),
  _Shape(
    name: r'a class holding a $',
    source: modelFile(
      '@Table()\nfinal class Note\$X {\n  const Note\$X({required this.id});'
      '\n\n  final int id;\n}\n',
    ),
    message: r"@Table(name: 'note$xes') on Note$X must be lowercase letters",
  ),
  _Shape(
    name: 'a table name with an accent',
    source: _note(parameters: 'required this.text', body: 'final String text;', annotation: "@Table(name: 'notés')"),
    message: "@Table(name: 'notés') on Note must be lowercase letters",
  ),
  _Shape(
    name: 'a column name with an accent',
    source: _note(parameters: 'required this.text', body: "@ColumnName('café')\n  final String text;"),
    message: "has the column name 'café', which is not lowercase letters",
  ),
  for (final type in ['BigInt', 'Iterable<int>', 'Object?', 'List<int>'])
    _Shape(
      name: 'a $type',
      source: _note(parameters: 'required this.value', body: 'final $type value;'),
      message: 'has the type $type, which the tables cannot keep',
    ),
  for (final type in ['BigInt', 'Uri', 'num'])
    _Shape(
      name: 'an extension type over $type',
      source: _note(
        parameters: 'required this.value',
        body: 'final Wrapped value;',
        before: 'extension type const Wrapped($type value) implements Object {}',
      ),
      message: 'has the type Wrapped, an extension type over $type',
    ),
  for (final annotation in ['Unique', 'Indexed', 'Searchable'])
    _Shape(
      name: '@$annotation on a list',
      source: _note(parameters: 'this.tags = const []', body: '@$annotation()\n  final List<Tag> tags;', before: _tag),
      message:
          'The field "tags" of Note is a list, kept in a table of its own, '
          'which takes no @$annotation()',
    ),
  _Shape(
    name: '@ColumnName on a list',
    source: _note(parameters: 'this.tags = const []', body: "@ColumnName('x')\n  final List<Tag> tags;", before: _tag),
    message: 'which takes no @ColumnName()',
  ),
  for (final MapEntry(key: annotation, value: field) in {
    'Searchable': '@Searchable()\n  final String s;',
    'Version': '@Version()\n  final int s;',
    'CreatedAt': '@CreatedAt()\n  final DateTime s;',
    'References': '@References(table: Tag)\n  final int s;',
  }.entries)
    _Shape(
      name: '@$annotation in an embedded class',
      source: _note(
        parameters: 'required this.inner',
        body: 'final Inner inner;',
        before:
            '$_tag\nfinal class Inner {\n  const Inner({required this.s});\n\n'
            '  $field\n}\n',
      ),
      message:
          'The field "s" of Inner is in the embedded class Inner, whose '
          'fields hold values only: it, which takes no @$annotation()',
    ),
  _Shape(
    name: 'a field named copyWith',
    source: _note(parameters: 'required this.copyWith', body: 'final int copyWith;'),
    message:
        'The field "copyWith" of Note takes a name the generated typed '
        'columns use',
  ),
  _Shape(
    name: 'a nullable version',
    source: _note(parameters: 'this.v', body: '@Version()\n  final int? v;'),
    message: 'is @Version() but a int?',
  ),
  _Shape(
    name: 'a version on the key',
    source: modelFile(
      '@Table()\nfinal class Note {\n  const Note({required this.id});\n\n'
      '  @Version()\n  final int id;\n}\n',
    ),
    message: 'The field "id" of Note is @Version() but the key',
  ),
  _Shape(
    name: 'a nullable created time',
    source: _note(parameters: 'this.at', body: '@CreatedAt()\n  final DateTime? at;'),
    message: 'is @CreatedAt() but a DateTime?',
  ),
  _Shape(
    name: 'a created time as the key',
    source: modelFile(
      '@Table()\nfinal class Note {\n  const Note({required this.at});\n\n'
      '  @CreatedAt()\n  @PrimaryKey()\n  final DateTime at;\n}\n',
    ),
    message: 'The key "at" of Note is a DateTime',
  ),
  _Shape(
    name: 'a created time with a default of now',
    source: _note(parameters: 'required this.at', body: '@CreatedAt()\n  @Default.now()\n  final DateTime at;'),
    message: 'is kept by the table (@CreatedAt), so a default would never',
  ),
  _Shape(
    name: 'a version with a default',
    source: _note(parameters: 'required this.v', body: '@Version()\n  @Default.value(5)\n  final int v;'),
    message: 'is kept by the table (@Version), so a default would never',
  ),
  _Shape(
    name: 'a converter that stores a bool',
    source: _note(
      parameters: 'required this.text',
      body: '@Convert(Flagged())\n  final String text;',
      before: _converter(name: 'Flagged', types: 'String, bool'),
    ),
    message:
        'is converted by Flagged to a bool, but a converter stores an '
        'int, a double, a String or a Uint8List',
  ),
  _Shape(
    name: 'a converter on a related row',
    source: _note(parameters: 'required this.tag', body: '@Convert(UriConverter())\n  final Tag tag;', before: _tag),
    message: 'but its converter UriConverter converts a Uri',
  ),
  _Shape(
    name: 'a converted key',
    source: modelFile(
      '@Table()\nfinal class Note {\n  const Note({required this.id});\n\n'
      '  @Convert(UriConverter())\n  final Uri id;\n}\n',
    ),
    message: 'The key "id" of Note is a Uri',
  ),
  _Shape(
    name: 'a Ref in an embedded class',
    source: _note(
      parameters: 'required this.inner',
      body: 'final Inner inner;',
      before:
          '$_tag\nfinal class Inner {\n  const Inner({required this.tag});\n\n'
          '  final Ref<Tag> tag;\n}\n',
    ),
    message: 'is a Ref<Tag> inside the embedded class Inner',
  ),
  _Shape(
    name: 'a class of another package that cannot be embedded',
    source: _note(
      parameters: 'required this.context',
      body: 'final Context context;',
      before: "import 'package:path/path.dart';",
    ),
    message:
        'The field "context" of Note is a Context, which the table would '
        'embed in its columns, one per field, but cannot',
  ),
  _Shape(
    name: 'an embedded class without field',
    source: _note(
      parameters: 'required this.inner',
      body: 'final Inner inner;',
      before: 'final class Inner {\n  const Inner();\n}\n',
    ),
    message:
        'The field "inner" of Note is an embedded Inner, which has no field '
        'and so no column to keep',
  ),
  for (final field in ['inner', 'tags'])
    _Shape(
      name: 'an index of several fields naming the field $field',
      source: _note(
        parameters: 'required this.inner, this.tags = const []',
        body: 'final Inner inner;\n\n  final List<Tag> tags;',
        annotation: "@Table(unique: [Index(['$field', 'id'])])",
        before:
            '$_tag\nfinal class Inner {\n  const Inner({required this.s});\n\n'
            '  final String s;\n}\n',
      ),
      message:
          'names "$field", a list or an embedded object, which no column '
          'holds',
    ),
  _Shape(
    name: 'an index naming a field twice',
    source: _note(
      parameters: 'required this.text',
      body: 'final String text;',
      annotation: "@Table(indexes: [Index(['text', 'text'])])",
    ),
    message: 'names a field twice',
  ),
  _Shape(
    name: 'the same index twice',
    source: _note(
      parameters: 'required this.text',
      body: 'final String text;',
      annotation: "@Table(indexes: [Index(['text', 'id']), Index(['text', 'id'])])",
    ),
    message:
        "@Table(indexes: [Index(['text', 'id'])]) on Note is declared "
        'twice: keep one',
  ),
  _Shape(
    name: 'an index over the fields of a unique constraint, in its order',
    source: _note(
      parameters: 'required this.text',
      body: 'final String text;',
      annotation:
          "@Table(indexes: [Index(['text', 'id'])], unique: "
          "[Index(['text', 'id'])])",
    ),
    message: 'the unique constraint already indexes them, remove this index',
  ),
  for (final duration in ['Duration.zero', 'Duration(days: -1)'])
    _Shape(
      name: 'an expiry of $duration',
      source: _note(
        parameters: 'required this.at',
        body: '@CreatedAt()\n  final DateTime at;',
        annotation: '@Table(expiresAfter: $duration)',
      ),
      message: 'which would hide every row: give it a positive duration',
    ),
  _Shape(
    name: 'two models naming one table',
    source: modelFile(
      "@Table(name: 'x')\nfinal class A {\n  const A({required this.id});\n\n"
      "  final int id;\n}\n\n@Table(name: 'x')\nfinal class B {\n  const "
      'B({required this.id});\n\n  final int id;\n}\n',
    ),
    message: 'The tables of A and B would both be NotesTables.x',
  ),
  _Shape(
    name: 'a table named like the table of a list',
    source: _note(
      parameters: 'this.tags = const []',
      body: 'final List<Tag> tags;',
      before:
          "$_tag\n@Table(name: 'notes_tags')\nfinal class Other {\n  const "
          'Other({required this.id});\n\n  final int id;\n}\n',
    ),
    message: 'The database would have two objects named notes_notes_tags',
  ),
  _Shape(
    name: 'a list of its own model',
    source: _note(parameters: 'this.children = const []', body: 'final List<Note> children;'),
    message: 'Note.children is a Note, the model that holds it',
  ),
  _Shape(
    name: 'a range on a related row',
    source: _note(parameters: 'required this.tag', body: '@Range(min: 0, max: 3)\n  final Tag tag;', before: _tag),
    message:
        'is a related row, kept as its key in a column always indexed, '
        'which takes no @Range()',
  ),
  _Shape(
    name: 'an enum by index on a text',
    source: _note(parameters: 'required this.s', body: '@EnumAs.index()\n  final String s;'),
    message: 'is a String, which is no enum: @EnumAs goes on an enum field',
  ),
  _Shape(
    name: 'a column name with capitals',
    source: _note(parameters: 'required this.text', body: "@ColumnName('Text')\n  final String text;"),
    message: "has the column name 'Text', which is not lowercase letters",
  ),
  _Shape(
    name: 'a column named like the key',
    source: _note(parameters: 'required this.text', body: "@ColumnName('id')\n  final String text;"),
    message: 'Two fields of Note have the column "id"',
  ),
  _Shape(
    name: 'a column named like the hidden column of the trash',
    source: _note(
      parameters: 'this.gone',
      body: "@ColumnName('deleted_at')\n  final DateTime? gone;",
      annotation: '@Table(isSoftDelete: true)',
    ),
    message: 'and a field whose column is deleted_at, the hidden column',
  ),
  for (final MapEntry(key: name, value: field) in {
    'rowid': 'final int rowid;',
    'oid': 'final int? oid;',
    'rowid by its column name': "@ColumnName('rowid')\n  final int r;",
  }.entries)
    _Shape(
      name: 'a field named $name',
      source: _note(parameters: 'required this.${field.split(' ').last.replaceAll(';', '')}', body: field),
      message: 'a name SQLite gives to the row id of each row',
    ),
];

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  Future<TablesOutcome> build({required String scenario, required String model, String? usage}) =>
      fixture.build(scenario: scenario, files: {'note.dart': model}, usage: usage);

  group('a shape the tables cannot keep is refused with what to change', () {
    for (var index = 0; index < _refused.length; index++) {
      final shape = _refused[index];
      test(shape.name, () async {
        // Arrange
        final model = shape.source;

        // Act
        final outcome = await build(scenario: 'refused_$index', model: model);

        // Assert
        expect(outcome.error, contains(shape.message), reason: '$outcome');
      });
    }
  });

  group('a shape the tables keep compiles', () {
    test('fields named after SQL words and generated members are quoted, '
        'filtered, ordered and updated', () async {
      // Arrange
      final model = _note(
        parameters:
            'required this.order, required this.group, required this.select, '
            'this.where, required this.from, required this.limit, '
            'required this.eq, required this.get, '
            'required this.draft, required this.key, required this.model, '
            'required this.row',
        body: '''
final int order;
  final String group;
  final String select;
  final String? where;
  final bool from;
  final int limit;
  final String eq;
  final String get;
  final String draft;
  final String key;
  final String model;
  final String row;''',
      );
      const usage = '''
import 'package:app/sql_words/database.tables.g.dart';
import 'package:app/sql_words/note.dart';

void use(NotesTables database, Note note) {
  database.notes
      .where((o) => o.order.gt(1)..group.eq('a')..where.isNull()..limit.lt(3))
      .order(column: (o) => o.select)
      .get();
  database.notes.where((o) => o.limit.eq(1)).update((o) => o.eq('x')..incrementOrder(1));
  note.copyWith(order: 2, where: () => null);
}
''';

      // Act
      final outcome = await build(scenario: 'sql_words', model: model, usage: usage);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      expect(
        schemaOf(database: database),
        containsAll([
          '  column order INTEGER notnull=1 pk=0 default=null',
          '  column where TEXT notnull=0 pk=0 default=null',
          '  column limit INTEGER notnull=1 pk=0 default=null',
        ]),
      );
    });

    for (final name in ['Column', 'Ref', 'Database', 'Condition', 'Field'])
      test('a model named $name, like a class of the package, compiles', () async {
        // Arrange
        final model = modelFile(
          '@Table()\nfinal class $name {\n  const $name({required this.id, '
          'required this.text});\n\n  final int id;\n  final String text;\n}\n',
        );

        // Act
        final outcome = await build(scenario: 'named_${name.toLowerCase()}', model: model);

        // Assert
        expect(outcome.error, isNull, reason: '$outcome');
        expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      });

    test('a factory as the unnamed constructor, and other constructors '
        'beside it, compile', () async {
      // Arrange
      final model = modelFile('''
@Table()
final class Note {
  factory Note({required int id, String text = ''}) => Note._(id, text);

  const Note._(this.id, this.text);

  const Note.empty() : id = 0, text = '';

  final int id;
  final String text;
}
''');

      // Act
      final outcome = await build(scenario: 'factory', model: model);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    });

    test('bytes, a type alias of a nullable int and a converted nullable '
        'field are columns', () async {
      // Arrange
      final model = _note(
        parameters: 'this.data, required this.bytes, this.count, this.link',
        body:
            'final Uint8List? data;\n  final Uint8List bytes;\n  final '
            'MaybeCount? count;\n  @Convert(UriConverter())\n  final Uri? link;',
        before: 'typedef MaybeCount = int?;',
      );

      // Act
      final outcome = await build(scenario: 'odd_values', model: model);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      expect(
        schemaOf(database: database),
        containsAll([
          '  column data BLOB notnull=0 pk=0 default=null',
          '  column bytes BLOB notnull=1 pk=0 default=null',
          '  column count INTEGER notnull=0 pk=0 default=null',
          '  column link TEXT notnull=0 pk=0 default=null',
        ]),
      );
    });

    test('@Unique on a related row and on a Ref is a unique index on the '
        'column of the key', () async {
      // Arrange
      final model = _note(
        parameters: 'required this.tag, this.other',
        body:
            '@Unique()\n  final Tag tag;\n\n  @Unique()\n  final Ref<Tag>? '
            'other;',
        before: _tag,
      );

      // Act
      final outcome = await build(scenario: 'unique_relation', model: model);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      expect(
        schemaOf(database: database),
        containsAll([
          '  index notes_notes_tag_id_unique unique=1 on tag_id',
          '  index notes_notes_other_id_unique unique=1 on other_id',
        ]),
      );
    });

    test('an embedded class used by two fields gives two sets of columns', () async {
      // Arrange
      final model = _note(
        parameters: 'required this.home, required this.work',
        body: 'final Place home;\n  final Place work;',
        before:
            'final class Place {\n  const Place({required this.city, '
            'this.zip});\n\n  final String city;\n  final String? zip;\n}\n',
      );

      // Act
      final outcome = await build(scenario: 'embedded_twice', model: model);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      expect(
        [
          for (final line in schemaOf(database: database))
            if (line.contains('column')) line.trim().split(' ')[1],
        ],
        ['id', 'home_city', 'home_zip', 'work_city', 'work_zip'],
      );
    });

    test('generated keys over extension types, a value converted by a '
        'converter of the project, and a soft delete with an expiry '
        'compile', () async {
      // Arrange
      final model = modelFile('''
final class Price {
  const Price(this.cents);

  final int cents;
}

final class PriceConverter extends ColumnConverter<Price, int> {
  const PriceConverter();

  @override
  int toSql(Price value) => value.cents;

  @override
  Price fromSql(int value) => Price(value);
}

extension type const NoteKey(String value) implements Object {}

extension type const TagKey(int value) implements Object {}

@Table()
final class Tag {
  const Tag({required this.id});

  @PrimaryKey.autoIncrement()
  final TagKey id;
}

@Table(isSoftDelete: true, expiresAfter: Duration(days: 1))
final class Note {
  const Note({required this.id, required this.price, required this.at});

  @PrimaryKey.uuid()
  final NoteKey id;

  @Convert(PriceConverter())
  final Price price;

  @CreatedAt()
  final DateTime at;
}
''');

      // Act
      final outcome = await build(scenario: 'generated_keys', model: model);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    });

    test('an index over the fields of a unique constraint in another order '
        'stays, since it sorts the rows another way', () async {
      // Arrange
      final model = _note(
        parameters: 'required this.text',
        body: 'final String text;',
        annotation:
            "@Table(indexes: [Index(['id', 'text'])], unique: "
            "[Index(['text', 'id'])])",
      );

      // Act
      final outcome = await build(scenario: 'index_twice', model: model);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      final database = replayed(history: outcome.history!);
      addTearDown(database.close);
      expect(
        [
          for (final line in schemaOf(database: database))
            if (line.contains('index')) line.trim(),
        ],
        ['index notes_notes_id_text_index unique=0 on id,text', 'index notes_notes_text_id_unique unique=1 on text,id'],
      );
    });
  });
}
