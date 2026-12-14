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

  const tag = '''
@Table(name: 'tags', onDelete: OnChange.cascade)
final class Tag {
  const Tag({required this.id, required this.label});

  final int id;
  final String label;
}
''';

  const country = '''
@Table(name: 'countries', onDelete: OnChange.setNull)
final class Country {
  const Country({required this.id});

  final String id;
}
''';

  String note({required String fields, required String parameters}) =>
      '''
@Table()
final class Note {
  const Note({required this.id, $parameters});

  final int id;
  $fields
}
''';

  test('a related row is a column of its key, indexed, refusing a key that '
      'names no row', () async {
    // Arrange
    final model = modelFile('''
$tag
$country
${note(fields: '''
final Tag tag;
  final Country? country;

  @ColumnName('second')
  final Tag? other;

  @Unique()
  final Country? home;''', parameters: 'required this.tag, this.country, this.other, this.home')}
''');

    // Act
    final outcome = await fixture.build(scenario: 'relation', files: {'note.dart': model});

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    expect(
      schemaOf(database: database, prefix: 'notes_notes'),
      containsAll([
        '  column tag_id INTEGER notnull=1 pk=0 default=null',
        '  column country_id TEXT notnull=0 pk=0 default=null',
        '  column second INTEGER notnull=0 pk=0 default=null',
        '  index notes_notes_tag_id_index unique=0 on tag_id',
        '  index notes_notes_home_id_unique unique=1 on home_id',
        '  references notes_tags.id from tag_id on delete CASCADE',
        '  references notes_countries.id from country_id on delete SET NULL',
      ]),
    );
  });

  test('a list is a table of the two keys and the position, named after the '
      'table and the field', () async {
    // Arrange
    final model = modelFile('''
$tag
$country
${note(fields: '''
final List<Tag> tags;
  final List<Country> visited;''', parameters: 'this.tags = const [], required this.visited')}
''');

    // Act
    final outcome = await fixture.build(scenario: 'lists', files: {'note.dart': model});

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    expect(schemaOf(database: database, prefix: 'notes_notes_'), [
      'table notes_notes_tags',
      '  column note_id INTEGER notnull=1 pk=0 default=null',
      '  column tag_id INTEGER notnull=1 pk=0 default=null',
      '  column position INTEGER notnull=1 pk=0 default=null',
      '  index notes_notes_tags_note_id_index unique=0 on note_id',
      '  index notes_notes_tags_tag_id_index unique=0 on tag_id',
      '  references notes_tags.id from tag_id on delete CASCADE',
      '  references notes_notes.id from note_id on delete CASCADE',
      'table notes_notes_visited',
      '  column note_id INTEGER notnull=1 pk=0 default=null',
      '  column country_id TEXT notnull=1 pk=0 default=null',
      '  column position INTEGER notnull=1 pk=0 default=null',
      '  index notes_notes_visited_country_id_index unique=0 on country_id',
      '  index notes_notes_visited_note_id_index unique=0 on note_id',
      '  references notes_countries.id from country_id on delete CASCADE',
      '  references notes_notes.id from note_id on delete CASCADE',
    ]);
    expect(outcome.code, contains('final List<Tag> tags;'));
  });

  test('an embedded object is a column per field, nested ones included, '
      'named after the field or its @ColumnName', () async {
    // Arrange
    final model = modelFile('''
final class Geo {
  const Geo({required this.lat, this.lng});

  final double lat;
  final double? lng;
}

final class Address {
  const Address({required this.city, required this.geo});

  @Unique()
  final String city;

  @ColumnName('point')
  final Geo geo;
}

${note(fields: '''
final Address home;

  @ColumnName('work')
  final Address office;''', parameters: 'required this.home, required this.office')}
''');

    // Act
    final outcome = await fixture.build(scenario: 'embedded', files: {'note.dart': model});

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    expect(
      schemaOf(database: database, prefix: 'notes_notes'),
      containsAll([
        '  column home_city TEXT notnull=1 pk=0 default=null',
        '  column home_point_lat REAL notnull=1 pk=0 default=null',
        '  column home_point_lng REAL notnull=0 pk=0 default=null',
        '  column work_city TEXT notnull=1 pk=0 default=null',
        '  index notes_notes_home_city_unique unique=1 on home_city',
        '  index notes_notes_work_city_unique unique=1 on work_city',
      ]),
    );
    expect('final class AddressColumns'.allMatches(outcome.code!), hasLength(1));
  });

  test('an embedded object with a default value is refused, as its '
      'draft could not copy it', () async {
    // Arrange
    final first = modelFile(note(fields: 'final String text;', parameters: 'required this.text'));
    final second = modelFile('''
$tag

final class Extra {
  const Extra({this.mood, this.score});

  final String? mood;
  final int? score;
}

${note(fields: '''
final String text;
  final Tag? tag;
  final List<Tag> tags;
  final Extra extra;''', parameters: 'required this.text, this.tag, this.tags = const [], this.extra = const Extra()')}
''');

    // Act
    final v1 = await fixture.build(scenario: 'grow', files: {'note.dart': first});
    final v2 = await fixture.build(scenario: 'grow', files: {'note.dart': second});

    // Assert
    expect(v1.recorded, ['v1']);
    expect(v2.error, contains('is an embedded Extra with a default value'));
  });

  test('a nullable relation, a list and a table added later are recorded on '
      'their own, and a database at version 1 upgrades to a new '
      'install', () async {
    // Arrange
    final first = modelFile(note(fields: 'final String text;', parameters: 'required this.text'));
    final second = modelFile('''
$tag

final class Extra {
  const Extra({this.mood, this.score});

  final String? mood;
  final int? score;
}

${note(fields: '''
final String text;
  final Tag? tag;
  final List<Tag> tags;
  final Extra extra;''', parameters: 'required this.text, this.tag, this.tags = const [], required this.extra')}
''');
    await fixture.build(scenario: 'added', files: {'note.dart': first});

    // Act
    final outcome = await fixture.build(scenario: 'added', files: {'note.dart': second});

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(outcome.recorded, ['v2']);
    final history = outcome.history!;
    final upgraded = replayed(history: history, version: 1);
    addTearDown(upgraded.close);
    upgraded.execute("INSERT INTO notes_notes (text) VALUES ('kept')");
    replayOn(database: upgraded, history: history, from: 1, to: 2);
    expect(schemaOf(database: upgraded), schemaOfLastVersion(history));
    expect(upgraded.select('SELECT text, tag_id FROM notes_notes').single['text'], 'kept');
  });

  test('a required relation or a required embedded field added later is '
      'refused with the step to write', () async {
    // Arrange
    final first = modelFile('$tag\n${note(fields: 'final String text;', parameters: 'required this.text')}');
    final relation = modelFile(
      '$tag\n${note(fields: 'final String text;\n  final Tag tag;', parameters: 'required this.text, required this.tag')}',
    );
    final embedded = modelFile('''
$tag

final class Extra {
  const Extra({required this.mood});

  final String mood;
}

${note(fields: 'final String text;\n  final Extra extra;', parameters: 'required this.text, required this.extra')}
''');
    await fixture.build(scenario: 'required_relation', files: {'note.dart': first});
    await fixture.build(scenario: 'required_embedded', files: {'note.dart': first});

    // Act
    final withRelation = await fixture.build(scenario: 'required_relation', files: {'note.dart': relation});
    final withEmbedded = await fixture.build(scenario: 'required_embedded', files: {'note.dart': embedded});

    // Assert
    expect(
      withRelation.error,
      allOf(contains('the column tag_id of notes_notes is new and required'), contains('@MigrationStep(2)')),
    );
    expect(withEmbedded.error, contains('the column extra_mood of notes_notes is new and required'));
  });

  test('a list removed later is refused, its table would be lost', () async {
    // Arrange
    final first = modelFile('$tag\n${note(fields: 'final List<Tag> tags;', parameters: 'this.tags = const []')}');
    final second = modelFile('$tag\n${note(fields: 'final String? text;', parameters: 'this.text')}');
    await fixture.build(scenario: 'list_removed', files: {'note.dart': first});

    // Act
    final outcome = await fixture.build(scenario: 'list_removed', files: {'note.dart': second});

    // Assert
    expect(outcome.error, contains('the table notes_notes_tags was removed or renamed'));
  });
}
