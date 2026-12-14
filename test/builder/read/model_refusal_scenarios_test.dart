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

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  Future<String?> refusalOf({
    required String scenario,
    required String model,
    Map<String, String> more = const {},
    String module = 'notes',
  }) async => (await fixture.build(scenario: scenario, files: {'note.dart': model, ...more}, module: module)).error;

  String tag(String body) => modelFile('''
@Table()
final class Tag {
  const Tag({required this.id, required this.label});

  final int id;
  final String label;
}

$body
''');

  group('a field of a type the tables cannot keep', () {
    for (final type in [
      'List<String>',
      'Map<String, int>',
      '(int, int)',
      'dynamic',
      'Object',
      'Uri',
      'Set<int>',
      'num',
      'Future<int>',
      'int Function()',
    ]) {
      test('$type is refused with what a field may be', () async {
        // Arrange
        final model = simpleModel(className: 'Note', fields: ['final $type tags;']);

        // Act
        final error = await refusalOf(scenario: 'type_${type.hashCode.abs()}', model: model);

        // Assert
        expect(
          error,
          allOf(
            startsWith(
              'The field "tags" of Note has the type $type, which the tables '
              'cannot keep.',
            ),
            contains(
              'A @Table field is a value (int, double, bool, String, '
              'DateTime, Duration, Uint8List, an enum, or an extension type '
              'over one of them, nullable or not), another @Table model',
            ),
            contains('a List of another @Table model'),
            contains('a final class of such values'),
          ),
        );
      });
    }

    test('an extension type over a list is refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final Tags tags;'],
      ).replaceFirst('@Table()', 'extension type const Tags(List<String> value) {}\n\n@Table()');

      // Act
      final error = await refusalOf(scenario: 'wrapped_list', model: model);

      // Assert
      expect(error, contains('has the type Tags, an extension type over List<String>'));
    });

    test('a key of an extension type that does not implement Object is '
        'refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final String text;'],
        key: 'final NoteId id;',
      ).replaceFirst('@Table()', 'extension type const NoteId(int value) {}\n\n@Table()');

      // Act
      final error = await refusalOf(scenario: 'not_object_key', model: model);

      // Assert
      expect(
        error,
        allOf(
          contains('is a NoteId, an extension type that does not implement Object'),
          contains('extension type const NoteId(int value) implements Object {}'),
        ),
      );
    });

    test('a nullable column of an extension type that does not implement '
        'Object is refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final Code? code;'],
      ).replaceFirst('@Table()', 'extension type const Code(String value) {}\n\n@Table()');

      // Act
      final error = await refusalOf(scenario: 'not_object_column', model: model);

      // Assert
      expect(error, contains('is a Code, an extension type that does not implement Object'));
    });

    test('a generic class is refused, embedded or not', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: ['final Box<int> box;']).replaceFirst(
        '@Table()',
        'final class Box<T> {\n  const Box({required this.value});\n\n'
            '  final T value;\n}\n\n@Table()',
      );

      // Act
      final error = await refusalOf(scenario: 'generic_box', model: model);

      // Assert
      expect(error, contains('has the type Box<int>, which the tables'));
    });
  });

  group('the class', () {
    test('a class that is not final is refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final String text;'],
      ).replaceFirst('final class Note', 'class Note');

      // Act
      final error = await refusalOf(scenario: 'not_final', model: model);

      // Assert
      expect(
        error,
        '@Table goes on a public, final, non-generic class whose fields are '
        'final: Note is not final, so a subclass could add fields the table '
        'does not hold.',
      );
    });

    test('a generic class is refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final String text;'],
      ).replaceFirst('final class Note {', 'final class Note<T> {');

      // Act
      final error = await refusalOf(scenario: 'generic', model: model);

      // Assert
      expect(error, contains('Note is generic'));
    });

    test('a field that is not final is refused', () async {
      // Arrange
      final model = modelFile('''
@Table()
final class Note {
  Note({required this.id, required this.text});

  final int id;

  String text;
}
''');

      // Act
      final error = await refusalOf(scenario: 'mutable', model: model);

      // Assert
      expect(
        error,
        'The field "text" of Note is not final: a row is an immutable value, '
        'write final text.',
      );
    });

    test('a field outside the constructor is refused', () async {
      // Arrange
      final model = modelFile('''
@Table()
final class Note {
  const Note({required this.id}) : text = '';

  final int id;

  final String text;
}
''');

      // Act
      final error = await refusalOf(scenario: 'outside', model: model);

      // Assert
      expect(error, contains('is not a named parameter of the constructor of Note'));
    });

    test('a positional parameter is refused', () async {
      // Arrange
      final model = modelFile('''
@Table()
final class Note {
  const Note(this.text, {required this.id});

  final int id;

  final String text;
}
''');

      // Act
      final error = await refusalOf(scenario: 'positional', model: model);

      // Assert
      expect(error, contains('The field "text" of Note is not a named parameter'));
    });

    test('a name the generated columns use is refused', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: ['final String values;']);

      // Act
      final error = await refusalOf(scenario: 'reserved', model: model);

      // Assert
      expect(
        error,
        allOf(
          contains(
            'The field "values" of Note takes a name the generated typed '
            'columns use',
          ),
          contains("@ColumnName('values')"),
        ),
      );
    });

    test('a column name that is not a SQL name is refused', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: ["@ColumnName('Bad Name')\n  final String text;"]);

      // Act
      final error = await refusalOf(scenario: 'column_name', model: model);

      // Assert
      expect(error, contains("has the column name 'Bad Name'"));
    });

    test('two fields with one column are refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final String text;', "@ColumnName('text')\n  final String other;"],
      );

      // Act
      final error = await refusalOf(scenario: 'same_column', model: model);

      // Assert
      expect(error, contains('Two fields of Note have the column "text"'));
    });

    test('a table name that is not a SQL name is refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['final String text;'],
        annotation: "@Table(name: 'My Notes')",
      );

      // Act
      final error = await refusalOf(scenario: 'table_name', model: model);

      // Assert
      expect(error, contains("@Table(name: 'My Notes') on Note must be lowercase letters"));
    });
  });

  group('the key', () {
    test('a model without id nor @PrimaryKey is refused', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: [], key: 'final String text;');

      // Act
      final error = await refusalOf(scenario: 'no_key', model: model);

      // Assert
      expect(
        error,
        'Note has no key: a @Table model holds a field named id, an int that '
        'SQLite gives to each new row (final int id) or a String that the app '
        'gives, or marks another field @PrimaryKey(), so that each row can be '
        'found, updated and deleted.',
      );
    });

    test('two keys are refused', () async {
      // Arrange
      final model = simpleModel(
        className: 'Note',
        fields: ['@PrimaryKey()\n  final int a;', '@PrimaryKey()\n  final int b;'],
      );

      // Act
      final error = await refusalOf(scenario: 'two_keys', model: model);

      // Assert
      expect(error, contains('Note has 2 @PrimaryKey fields (a, b)'));
    });

    test('a nullable or double key is refused', () async {
      // Arrange
      final nullable = simpleModel(className: 'Note', fields: [], key: 'final int? id;');
      final real = simpleModel(className: 'Note', fields: [], key: 'final double id;');

      // Act
      final first = await refusalOf(scenario: 'nullable_key', model: nullable);
      final second = await refusalOf(scenario: 'double_key', model: real);

      // Assert
      expect(first, contains('The key "id" of Note is a int?'));
      expect(second, contains('The key "id" of Note is a double'));
    });

    test('an auto-increment text key is refused', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: [], key: '@PrimaryKey.autoIncrement()\n  final String id;');

      // Act
      final error = await refusalOf(scenario: 'text_auto', model: model);

      // Assert
      expect(error, contains('SQLite only gives int keys'));
    });

    test('a key that is a related row is refused', () async {
      // Arrange
      final model = tag('''
@Table()
final class Note {
  const Note({required this.id});

  final Tag id;
}
''');

      // Act
      final error = await refusalOf(scenario: 'relation_key', model: model);

      // Assert
      expect(error, contains('The key "id" of Note is a related row'));
    });
  });

  group('the relations', () {
    test('a model of another package is refused', () async {
      // Arrange
      final model = modelFile('''
import 'package:app/elsewhere/author.dart';

@Table()
final class Note {
  const Note({required this.id, required this.author});

  final int id;
  final Author author;
}
''');
      final author = simpleModel(className: 'Author', fields: ['final String name;']);

      // Act
      final error = await refusalOf(
        scenario: 'outside_relation',
        model: model,
        more: {'../elsewhere/author.dart': author},
      );

      // Assert
      expect(
        error,
        contains(
          'The field "author" of Note holds a Author, a @Table model of '
          'another package: a relation stays inside its package',
        ),
      );
    });

    test('a model that holds itself is refused with the Ref to keep', () async {
      // Arrange
      final model = simpleModel(className: 'Folder', fields: ['final Folder? parent;']);

      // Act
      final error = await refusalOf(scenario: 'self', model: model);

      // Assert
      expect(
        error,
        allOf(
          startsWith('Folder.parent is a Folder, the model that holds it'),
          contains('without end'),
          contains('final Ref<Folder>? parent'),
        ),
      );
    });

    test('two models that hold each other are refused', () async {
      // Arrange
      final model = modelFile('''
@Table()
final class Author {
  const Author({required this.id, this.books = const []});

  final int id;
  final List<Book> books;
}

@Table()
final class Book {
  const Book({required this.id, required this.author});

  final int id;
  final Author author;
}
''');

      // Act
      final error = await refusalOf(scenario: 'two_way', model: model);

      // Assert
      expect(
        error,
        allOf(
          startsWith(
            'Author.books and Book.author make a loop through Author, then '
            'Book, then Author',
          ),
          contains('Keep the relation on one side only'),
        ),
      );
    });

    test('a loop through three models is refused', () async {
      // Arrange
      final model = modelFile('''
@Table()
final class A {
  const A({required this.id, this.b});

  final int id;
  final B? b;
}

@Table()
final class B {
  const B({required this.id, this.c});

  final int id;
  final C? c;
}

@Table()
final class C {
  const C({required this.id, this.a});

  final int id;
  final A? a;
}
''');

      // Act
      final error = await refusalOf(scenario: 'three_way', model: model);

      // Assert
      expect(error, contains('make a loop through A, then B, then C, then A'));
    });

    test('setNull on a relation that cannot hold null is refused', () async {
      // Arrange
      final model = modelFile('''
@Table(onDelete: OnChange.setNull)
final class Tag {
  const Tag({required this.id});

  final int id;
}

@Table()
final class Note {
  const Note({required this.id, required this.tag});

  final int id;
  final Tag tag;
}
''');

      // Act
      final error = await refusalOf(scenario: 'set_null', model: model);

      // Assert
      expect(
        error,
        contains(
          'refers to a Tag with onDelete: OnChange.setNull, but cannot hold '
          'null',
        ),
      );
    });

    test('an index on a related row is refused, it has one', () async {
      // Arrange
      final model = tag('''
@Table()
final class Note {
  const Note({required this.id, required this.tag});

  final int id;

  @Indexed()
  final Tag tag;
}
''');

      // Act
      final error = await refusalOf(scenario: 'indexed_relation', model: model);

      // Assert
      expect(error, contains('takes no @Indexed(): remove it'));
    });

    test('a nullable list, a list of nullable items and a default list are '
        'refused', () async {
      // Arrange
      String note({required String field, String parameter = 'this.tags'}) => tag('''
@Table()
final class Note {
  const Note({required this.id, $parameter});

  final int id;
  final $field tags;
}
''');

      // Act
      final nullable = await refusalOf(
        scenario: 'null_list',
        model: note(field: 'List<Tag>?'),
      );
      final items = await refusalOf(
        scenario: 'null_items',
        model: note(field: 'List<Tag?>'),
      );
      final full = await refusalOf(
        scenario: 'full_list',
        model: note(field: 'List<Tag>', parameter: 'this.tags = const [Tag(id: 1, label: "a")]'),
      );

      // Assert
      expect(nullable, contains('but a list is never null'));
      expect(items, contains('has the type List<Tag?>, which the tables'));
      expect(full, contains('the only default a list takes is const []'));
    });
  });

  group('the embedded objects', () {
    String embedded({required String fields, String address = ''}) => modelFile('''
$address
@Table()
final class Note {
  const Note({required this.id, required this.place});

  final int id;
  $fields
}
''');

    const address = '''
final class Address {
  const Address({required this.city});

  final String city;
}
''';

    test('a nullable embedded object is refused', () async {
      // Arrange
      final model = embedded(fields: 'final Address? place;', address: address);

      // Act
      final error = await refusalOf(scenario: 'nullable_embedded', model: model);

      // Assert
      expect(error, contains('is a Address?, an embedded object that may be null'));
    });

    test('an embedded class that is not final is refused', () async {
      // Arrange
      final model = embedded(fields: 'final Address place;', address: address.replaceFirst('final class', 'class'));

      // Act
      final error = await refusalOf(scenario: 'open_embedded', model: model);

      // Assert
      expect(error, contains('An embedded class goes on a public, final, non-generic class'));
    });

    test('an embedded object holding a model or a list is refused', () async {
      // Arrange
      final holder = tag('''
final class Address {
  const Address({required this.tag});

  final Tag tag;
}

@Table()
final class Note {
  const Note({required this.id, required this.place});

  final int id;
  final Address place;
}
''');

      // Act
      final error = await refusalOf(scenario: 'embedded_relation', model: holder);

      // Assert
      expect(
        error,
        contains(
          'is a Tag, a @Table model, inside the embedded class Address: an '
          'embedded object holds values and other embedded objects only. Move '
          'the field to Note',
        ),
      );
    });

    test('an embedded object that holds itself, or too deep, is refused', () async {
      // Arrange
      final itself = embedded(
        fields: 'final Node place;',
        address: '''
final class Node {
  const Node({required this.next});

  final Node next;
}
''',
      );
      final deep = embedded(
        fields: 'final L1 place;',
        address: '''
final class L1 { const L1({required this.next}); final L2 next; }
final class L2 { const L2({required this.next}); final L3 next; }
final class L3 { const L3({required this.next}); final L4 next; }
final class L4 { const L4({required this.next}); final L5 next; }
final class L5 { const L5({required this.value}); final int value; }
''',
      );

      // Act
      final first = await refusalOf(scenario: 'embedded_itself', model: itself);
      final second = await refusalOf(scenario: 'embedded_deep', model: deep);

      // Assert
      expect(first, contains('which embeds itself through Note, Node'));
      expect(second, contains('more than 4 objects deep'));
    });
  });

  group('the package', () {
    test('a module name that cannot prefix a table is refused', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: ['final String text;']);

      // Act
      final error = await refusalOf(scenario: 'module_name', model: model, module: 'Notes');

      // Assert
      expect(
        error,
        contains(
          'The tables of the package take the module name Notes, which '
          'cannot prefix a table',
        ),
      );
    });

    test('a table named like a member of the generated tables is refused', () async {
      // Arrange
      final model = simpleModel(className: 'Note', fields: ['final String text;'], annotation: "@Table(name: 'open')");

      // Act
      final error = await refusalOf(scenario: 'reserved_getter', model: model);

      // Assert
      expect(
        error,
        contains(
          'The table of Note would be NotesTables.open, a name the '
          'generated tables already take',
        ),
      );
    });

    test('a reference outside the package is refused', () async {
      // Arrange
      final model = modelFile('''
import 'package:app/elsewhere_ref/folder.dart';

@Table()
final class Note {
  const Note({required this.id, this.folderId});

  final int id;

  @References(table: Folder)
  final int? folderId;
}
''');

      // Act
      final error = await refusalOf(
        scenario: 'outside_ref',
        model: model,
        more: {
          '../elsewhere_ref/folder.dart': simpleModel(className: 'Folder', fields: ['final String name;']),
        },
      );

      // Assert
      expect(error, contains('refers to Folder, which is no @Table model of this package'));
    });

    test('a reference of another type than the key is refused', () async {
      // Arrange
      final model =
          '${simpleModel(className: 'Note', fields: ['@References(table: Folder)\n  final String? folderId;'])}\n'
          '${simpleModel(className: 'Folder', fields: ['final String name;']).split('\n').skip(4).join('\n')}';

      // Act
      final error = await refusalOf(scenario: 'ref_type', model: model);

      // Assert
      expect(error, contains('whose key is a int, but holds a String'));
    });
  });
}
