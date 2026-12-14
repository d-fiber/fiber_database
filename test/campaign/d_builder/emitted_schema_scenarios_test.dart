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

const String _tag = '''
@Table(onDelete: OnChange.cascade)
final class Tag {
  const Tag({required this.id, required this.label});

  final int id;

  @Unique()
  final String label;
}
''';

const String _author = '''
@Table(name: 'authors')
final class Author {
  const Author({required this.id, required this.name});

  @PrimaryKey.uuid()
  final String id;

  final String name;
}
''';

const String _everything = '''
enum Mood { calm, busy }

extension type const Count(int value) implements Object {}

final class Point {
  const Point({required this.x, this.y});

  final double x;
  final double? y;
}

final class Place {
  const Place({required this.city, required this.point});

  @Indexed()
  final String city;

  final Point point;
}

@Table(
  isSoftDelete: true,
  indexes: [Index(['mood', 'count'])],
  unique: [Index(['author', 'title'])],
)
final class Note {
  const Note({
    required this.id,
    required this.title,
    required this.author,
    required this.place,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.seen,
    this.count = const Count(3),
    this.ratio = 0.5,
    this.done = false,
    this.mood = Mood.calm,
    this.level = Mood.busy,
    this.at,
    this.span = Duration.zero,
    this.data,
    this.link,
    this.coauthor,
    this.parent,
    this.tags = const [],
    this.folder,
  });

  final int id;

  @Searchable()
  @TextLength(min: 1, max: 80)
  final String title;

  final Count count;
  final double ratio;
  final bool done;
  final Mood mood;

  @EnumAs.index()
  final Mood level;

  final DateTime? at;
  final Duration span;
  final Uint8List? data;

  @Convert(UriConverter())
  final Uri? link;

  final Author author;

  @References(onDelete: OnChange.setNull)
  final Author? coauthor;

  @References(onDelete: OnChange.cascade)
  final Ref<Note>? parent;

  final List<Tag> tags;

  @References(table: Tag, onDelete: OnChange.restrict)
  @ColumnName('folder_key')
  final int? folder;

  final Place place;

  @CreatedAt()
  final DateTime createdAt;

  @UpdatedAt()
  final DateTime updatedAt;

  @Version()
  final int version;

  @Default.now()
  final DateTime seen;
}
''';

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  test('every kind of column is created with its type, its null, its '
      'default, its indexes and its references, as SQLite reads them back', () async {
    // Arrange
    final files = {'note.dart': modelFile('$_tag\n$_author\n$_everything')};

    // Act
    final outcome = await fixture.build(scenario: 'everything', files: files);

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    expect(schemaOf(database: database), [
      'table notes_authors',
      '  column id TEXT notnull=1 pk=1 default=null',
      '  column name TEXT notnull=1 pk=0 default=null',
      'table notes_notes',
      '  column id INTEGER notnull=0 pk=1 default=null',
      '  column title TEXT notnull=1 pk=0 default=null',
      '  column count INTEGER notnull=1 pk=0 default=3',
      '  column ratio REAL notnull=1 pk=0 default=0.5',
      '  column done INTEGER notnull=1 pk=0 default=0',
      "  column mood TEXT notnull=1 pk=0 default='calm'",
      '  column level INTEGER notnull=1 pk=0 default=1',
      '  column at INTEGER notnull=0 pk=0 default=null',
      '  column span INTEGER notnull=1 pk=0 default=0',
      '  column data BLOB notnull=0 pk=0 default=null',
      '  column link TEXT notnull=0 pk=0 default=null',
      '  column author_id TEXT notnull=1 pk=0 default=null',
      '  column coauthor_id TEXT notnull=0 pk=0 default=null',
      '  column parent_id INTEGER notnull=0 pk=0 default=null',
      '  column folder_key INTEGER notnull=0 pk=0 default=null',
      '  column place_city TEXT notnull=1 pk=0 default=null',
      '  column place_point_x REAL notnull=1 pk=0 default=null',
      '  column place_point_y REAL notnull=0 pk=0 default=null',
      '  column created_at INTEGER notnull=1 pk=0 default=null',
      '  column updated_at INTEGER notnull=1 pk=0 default=null',
      '  column version INTEGER notnull=1 pk=0 default=null',
      "  column seen INTEGER notnull=1 pk=0 default=CAST((julianday('now') - 2440587.5) * 86400000000 AS INTEGER)",
      '  column deleted_at INTEGER notnull=0 pk=0 default=null',
      '  index notes_notes_author_id_title_unique unique=1 partial on author_id,title',
      '  index notes_notes_coauthor_id_index unique=0 on coauthor_id',
      '  index notes_notes_folder_key_index unique=0 on folder_key',
      '  index notes_notes_mood_count_index unique=0 on mood,count',
      '  index notes_notes_parent_id_index unique=0 on parent_id',
      '  index notes_notes_place_city_index unique=0 on place_city',
      '  references notes_tags.id from folder_key on delete RESTRICT',
      '  references notes_notes.id from parent_id on delete CASCADE',
      '  references notes_authors.id from coauthor_id on delete SET NULL',
      '  references notes_authors.id from author_id on delete NO ACTION',
      'table notes_notes_search',
      '  column title  notnull=0 pk=0 default=null',
      'table notes_notes_search_config',
      '  column k  notnull=1 pk=1 default=null',
      '  column v  notnull=0 pk=0 default=null',
      'table notes_notes_search_data',
      '  column id INTEGER notnull=0 pk=1 default=null',
      '  column block BLOB notnull=0 pk=0 default=null',
      'table notes_notes_search_docsize',
      '  column id INTEGER notnull=0 pk=1 default=null',
      '  column sz BLOB notnull=0 pk=0 default=null',
      'table notes_notes_search_idx',
      '  column segid  notnull=1 pk=1 default=null',
      '  column term  notnull=1 pk=2 default=null',
      '  column pgno  notnull=0 pk=0 default=null',
      'table notes_notes_tags',
      '  column note_id INTEGER notnull=1 pk=0 default=null',
      '  column tag_id INTEGER notnull=1 pk=0 default=null',
      '  column position INTEGER notnull=1 pk=0 default=null',
      '  index notes_notes_tags_note_id_index unique=0 on note_id',
      '  index notes_notes_tags_tag_id_index unique=0 on tag_id',
      '  references notes_tags.id from tag_id on delete CASCADE',
      '  references notes_notes.id from note_id on delete CASCADE',
      'table notes_tags',
      '  column id INTEGER notnull=0 pk=1 default=null',
      '  column label TEXT notnull=1 pk=0 default=null',
      '  index notes_tags_label_unique unique=1 on label',
    ]);
    expect(
      [
        for (final row in database.select(
          "SELECT type, name FROM sqlite_master WHERE type IN ('trigger', "
          "'view') ORDER BY name",
        ))
          '${row['type']} ${row['name']}',
      ],
      ['trigger notes_notes_search_delete', 'trigger notes_notes_search_insert', 'trigger notes_notes_search_update'],
    );
    expect(schemaOfLastVersion(outcome.history!), schemaOf(database: database));
  });

  test('the same models give the same bytes in another package, whatever '
      'the order their files are written in', () async {
    // Arrange
    final other = await TablesFixture.create();
    addTearDown(other.dispose);
    final files = {
      'tag.dart': modelFile(_tag),
      'author.dart': modelFile(_author),
      'note.dart': modelFile("import 'author.dart';\nimport 'tag.dart';\n$_everything"),
    };
    final reversed = Map.fromEntries(files.entries.toList().reversed);

    // Act
    final first = await fixture.build(scenario: 'same', files: files);
    final second = await other.build(scenario: 'same', files: reversed);

    // Assert
    expect(first.error, isNull, reason: '$first');
    expect(second.code, first.code);
    expect(other.historyText('same'), fixture.historyText('same'));
  });

  test('models moved between files, or declared in another order, record '
      'no version', () async {
    // Arrange
    await fixture.build(scenario: 'moved', files: {'all.dart': modelFile('$_tag\n$_author')});
    final history = fixture.historyText('moved');

    // Act
    final reordered = await fixture.build(scenario: 'moved', files: {'all.dart': modelFile('$_author\n$_tag')});
    final split = await fixture.build(
      scenario: 'moved',
      files: {'all.dart': modelFile(_tag), 'author.dart': modelFile(_author)},
    );

    // Assert
    expect(reordered.error, isNull, reason: '$reordered');
    expect(reordered.recorded, isEmpty);
    expect(split.error, isNull, reason: '$split');
    expect(split.recorded, isEmpty);
    expect(fixture.historyText('moved'), history);
  });

  test('fields declared in another order record no version, and keep the '
      'columns of the history in their order', () async {
    // Arrange
    String model({required bool isSameWhenSwapped}) => simpleModel(
      className: 'Note',
      fields: isSameWhenSwapped ? ['final int? b;', 'final String a;'] : ['final String a;', 'final int? b;'],
    );
    await fixture.build(scenario: 'fields_moved', files: {'note.dart': model(isSameWhenSwapped: false)});

    // Act
    final outcome = await fixture.build(scenario: 'fields_moved', files: {'note.dart': model(isSameWhenSwapped: true)});

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.recorded, isEmpty);
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
  });
}
