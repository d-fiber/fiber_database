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

  test('every kind of field, default and option compiles with its API', () async {
    // Arrange
    final model = modelFile(r'''
enum Mood { calm, busy }

extension type const Code(String value) implements Object {}

extension type const Level(Mood value) implements Object {}

extension type Hidden._(int value) implements Object {}

@Table(name: 'items')
final class Item {
  const Item({
    required this.code,
    required this.name,
    this.count = 3,
    this.ratio = 0.5,
    this.done = false,
    this.label = "it's \$5",
    this.mood = Mood.calm,
    this.wait = const Duration(minutes: 2),
    this.level = const Level(Mood.busy),
    this.at,
    this.bytes,
    this.hidden,
    this.parent,
  });

  @PrimaryKey()
  final Code code;

  @Unique()
  @ColumnName('title')
  final String name;

  @Indexed()
  final int count;

  final double ratio;

  final bool done;

  final String label;

  final Mood mood;

  final Duration wait;

  final Level level;

  final DateTime? at;

  final Uint8List? bytes;

  final Hidden? hidden;

  @References(table: Item, onDelete: OnChange.setNull)
  final Code? parent;
}
''');
    final files = {'item.dart': model};
    const usage = '''
import 'package:app/kinds/database.tables.g.dart';
import 'package:app/kinds/item.dart';
import 'package:fiber_database/fiber_database.dart';

Future<void> use() async {
  final database = NotesTables();
  await database.initialize();
  final items = database.items;
  final Item item = items.insert(const Item(code: Code('a'), name: 'A')).orThrow();
  final Item? found = items.key(const Code('a')).get();
  final Item required = items.key(const Code('a')).require();
  final Stream<Item?> one = items.key(const Code('a')).stream();
  final List<Item> rows = items
      .where((o) => o.name.startsWith('A')..count.between(low: 1, high: 9)..done.eq(false)
        ..level.isIn(const [Level(Mood.calm)])..at.isNull()..bytes.isNotNull()
        ..any((o) => o.wait.gt(Duration.zero)..ratio.lte(1))
        ..not((o) => o.mood.neq(Mood.busy)..label.containsIgnoringCase('x')))
      .order(column: (o) => o.count, isDescending: true)
      .order(column: (o) => o.name)
      .offset(1)
      .limit(5)
      .get();
  final int count = items.all.count();
  final bool exists = items.where((o) => o.code.eq(const Code('a'))).exists();
  final WriteResult<int> updated = items
      .where((o) => o.parent.eq(null))
      .update((o) => o.name('B')..incrementCount(1)..incrementRatio(0.5)
        ..level(const Level(Mood.calm))..hidden(null)..at(DateTime.now()));
  items.save(item);
  items.update(item);
  items.key(item.code).delete();
  items.keys(const [Code('a')]).delete();
  database.transaction(() => items.all.insert(const [Item(code: Code('b'), name: 'B')]));
  items.all.save([item]);
  items.expired.purge();
  final Stream<List<Item>> followed = items.all.stream();
  final ListSelection<Item> selection = ListSelection.of(items.order(column: (o) => o.name));
  final KeySelection<Item> atKey = KeySelection.of(items.key(const Code('a')));
  selection.delete();
  atKey.delete();
  items.all.delete();
  print([found, required, one, rows, count, exists, updated, followed, selection.get(), atKey.get()]);
}
''';

    // Act
    final outcome = await fixture.build(scenario: 'kinds', files: files, usage: usage);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final history = fixture.historyText('kinds');
    expect(
      history,
      allOf(
        contains('CREATE TABLE "notes_items"'),
        contains(r'''"label" TEXT NOT NULL DEFAULT \'it\'\'s \$5'''),
        contains('"wait" INTEGER NOT NULL DEFAULT 120000000'),
        contains(r'''"level" TEXT NOT NULL DEFAULT \'busy'''),
        contains('REFERENCES "notes_items" ("code") ON DELETE SET NULL'),
        contains(r"defaultSql: '\'it\'\'s \$5\''"),
      ),
    );
    expect(
      outcome.code,
      allOf(
        contains('final value => value as Hidden'),
        contains('Level(row.enumeration(index: at + 8, choices: Mood.values))'),
      ),
    );
  });

  test('the defaults of the constructor are copied to the draft', () async {
    // Arrange
    final model = modelFile(r'''
enum Mood { calm, busy }

extension type const Level(Mood value) implements Object {}

@Table()
final class Entry {
  const Entry({
    required this.id,
    this.label = "it's \$5",
    this.wait = const Duration(minutes: 2),
    this.level = const Level(Mood.busy),
    this.ratio = 0.5,
  });

  final int id;

  final String label;

  final Duration wait;

  final Level level;

  final double ratio;
}
''');
    final files = {'entry.dart': model};
    const usage = '''
import 'package:app/defaults/database.tables.g.dart';

const EntryDraft draft = EntryDraft();
''';

    // Act
    final outcome = await fixture.build(scenario: 'defaults', files: files, usage: usage);

    // Assert
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(
      outcome.code,
      allOf(
        contains(r"this.label = 'it\'s \$5'"),
        contains('this.wait = const Duration(microseconds: 120000000)'),
        contains('this.level = const Level(Mood.busy)'),
        contains('this.ratio = 0.5'),
      ),
    );
  });

  test('an enum key, a table without row id and converters of '
      'parameterized types compile', () async {
    // Arrange
    final model = modelFile(r'''
enum Mood { calm, busy }

final class CsvConverter<T extends Object>
    extends ColumnConverter<List<T>, String> {
  const CsvConverter();

  @override
  String toSql(List<T> value) => value.join(',');

  @override
  List<T> fromSql(String value) => throw UnimplementedError(value);
}

final class MapConverter extends ColumnConverter<Map<String, Object?>, String> {
  const MapConverter();

  @override
  String toSql(Map<String, Object?> value) => '$value';

  @override
  Map<String, Object?> fromSql(String value) => const {};
}

final class SecondsConverter extends ColumnConverter<Duration, int> {
  const SecondsConverter();

  @override
  int toSql(Duration value) => value.inSeconds;

  @override
  Duration fromSql(int value) => Duration(seconds: value);
}

@Table(primaryKey: ['mood', 'day'], isWithoutRowId: true)
final class Tally {
  const Tally({
    required this.mood,
    required this.day,
    this.ids,
    this.extra,
    this.spent = Duration.zero,
  });

  final Mood mood;

  final int day;

  @Convert(CsvConverter<int>())
  final List<int>? ids;

  @Convert(MapConverter())
  final Map<String, Object?>? extra;

  @Convert(SecondsConverter())
  @Default.stored(0)
  final Duration spent;
}
''');
    final files = {'tally.dart': model};
    const usage = '''
import 'package:app/enum_keys/database.tables.g.dart';
import 'package:app/enum_keys/tally.dart';

void use(NotesTables db) {
  db.tallies.key(const TallyKey(mood: Mood.calm, day: 1)).get();
  db.tallies.key(const TallyKey(mood: Mood.busy, day: 2)).update((o) => o.ids(const [1, 2]));
  db.tallies.unique((t) => [t.mood, t.day]).merge(
    const Tally(mood: Mood.calm, day: 1),
    onUpdate: (u) => u.spent(Duration.zero),
  );
}
''';

    // Act
    final outcome = await fixture.build(scenario: 'enum_keys', files: files, usage: usage);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(
      fixture.historyText('enum_keys'),
      allOf(
        contains('STRICT, WITHOUT ROWID'),
        contains('"spent" INTEGER NOT NULL DEFAULT 0'),
        contains('isWithoutRowId: true'),
      ),
    );
    expect(outcome.code, contains('const CsvConverter<int>()'));
  });

  test('a model without an auto-increment key is its own draft', () async {
    // Arrange
    final files = {
      'tag.dart': simpleModel(
        className: 'Tag',
        fields: ['final int uses;'],
        key: '@PrimaryKey()\n  final String name;',
      ),
    };

    // Act
    final outcome = await fixture.build(scenario: 'own_draft', files: files);

    // Assert
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(outcome.code, contains('db.TableClient<Tag, String, TagWhere, TagUpdates, Tag>'));
    expect(outcome.code, isNot(contains('TagDraft')));
  });

  test('a getter and a static field are not columns', () async {
    // Arrange
    final files = {
      'note.dart': modelFile('''
@Table()
final class Note {
  const Note({required this.id, required this.text});

  static const int limit = 3;

  final int id;

  final String text;

  int get length => text.length;
}
'''),
    };

    // Act
    final outcome = await fixture.build(scenario: 'getters', files: files);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.code, contains("columns: ['id', 'text']"));
  });

  test('relations, lists, embedded objects and joins compile with their API', () async {
    // Arrange
    final model = modelFile('''
final class Geo {
  const Geo({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

final class Address {
  const Address({required this.city, required this.geo, this.zip});

  @Indexed()
  final String city;
  final Geo geo;
  final String? zip;
}

@Table(onDelete: OnChange.cascade)
final class Tag {
  const Tag({required this.id, required this.label});

  final int id;

  @Unique()
  final String label;
}

@Table()
final class Author {
  const Author({required this.id, required this.name, required this.address});

  final int id;
  final String name;
  final Address address;
}

@Table()
final class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    this.coauthor,
    this.tags = const [],
  });

  final int id;
  final String title;

  @ColumnName('writer')
  final Author author;

  final Author? coauthor;
  final List<Tag> tags;
}
''');
    const usage = '''
import 'package:app/relations/database.tables.g.dart';
import 'package:app/relations/note.dart';
import 'package:fiber_database/fiber_database.dart';

Future<void> use() async {
  final db = NotesTables();
  await db.initialize();
  final author = db.authors
      .insert(const AuthorDraft(
        name: 'Victor Hugo',
        address: Address(city: 'Paris', geo: Geo(lat: 48.8, lng: 2.3)),
      ))
      .orThrow();
  final Tag tag = db.tags.insert(const TagDraft('novel')).orThrow();
  final Book book = db.books
      .insert(BookDraft(title: 'Les Misérables', author: author, tags: [tag]))
      .orThrow();
  final List<Book> books = db.books
      .where((b) => b.author.name.eq('Victor Hugo')
        ..author.address.city.eq('Paris')
        ..author.address.geo.lat.gt(40)
        ..coauthor.isNull()
        ..tags.any((t) => t.label.eq('novel')))
      .order(column: (b) => b.author.name)
      .without((b) => b.tags)
      .limit(10)
      .get();
  db.books.where((b) => b.id.eq(book.id)).update((o) => o.author(author)..coauthor(null));
  db.authors.where((a) => a.id.eq(author.id)).update(
    (o) => o.address(const Address(city: 'Lyon', geo: Geo(lat: 45.7, lng: 4.8))),
  );
  final List<Joined2<Book, Author>> pairs = db.books
      .join(other: db.authors, on: (first, second) => first.author.id.eqColumn(second.id))
      .where((first, second) => second.name.startsWith('V'))
      .order(column: (first, second) => first.title, isDescending: true)
      .limit(5)
      .get();
  final List<Joined2<Author, Book?>> lonely = db.authors
      .leftJoin(other: db.books, on: (first, second) => second.coauthor.id.eqColumn(first.id))
      .get();
  final List<Counted<Author>> counts = db.authors
      .leftJoin(other: db.books, on: (first, second) => second.author.id.eqColumn(first.id))
      .countPerFirst();
  final List<Joined3<Book, Author, Tag?>> three = db.books
      .join(other: db.authors, on: (first, second) => first.author.id.eqColumn(second.id))
      .leftJoin(other: db.tags, on: (first, second, third) => third.label.eqColumn(first.title))
      .get();
  final Stream<List<Joined2<Book, Author>>> followed = db.books
      .join(other: db.authors, on: (first, second) => first.author.id.eqColumn(second.id))
      .stream();
  print([books, pairs, lonely, counts, three, followed]);
  await db.dispose();
}
''';

    // Act
    final outcome = await fixture.build(scenario: 'relations', files: {'note.dart': model}, usage: usage);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(
      fixture.historyText('relations'),
      allOf(
        contains('"writer" INTEGER NOT NULL REFERENCES "notes_authors" ("id")'),
        contains('"coauthor_id" INTEGER REFERENCES "notes_authors" ("id")'),
        contains('"address_geo_lat" REAL NOT NULL'),
        contains('CREATE INDEX "notes_authors_address_city_index"'),
        contains(
          'CREATE TABLE "notes_books_tags" ("book_id" INTEGER NOT NULL '
          'REFERENCES "notes_books" ("id") ON DELETE CASCADE, "tag_id" INTEGER '
          'NOT NULL REFERENCES "notes_tags" ("id") ON DELETE CASCADE, '
          '"position" INTEGER NOT NULL) STRICT',
        ),
      ),
    );
    expect(
      outcome.code,
      allOf(
        contains('final class NullableAuthorColumns<R extends Object>'),
        contains('final class AddressColumns<R extends Object>'),
        contains('final class GeoColumns<R extends Object>'),
        isNot(contains('NullableTagColumns')),
      ),
    );
  });
}
