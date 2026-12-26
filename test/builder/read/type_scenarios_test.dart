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

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../support/builder/history_replay.dart';
import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  Map<String, String> files({required String scenario, required String model}) => {'note.dart': modelFile(model)};

  test('every type, nullable or not, and an extension type over each '
      'compiles', () async {
    // Arrange
    const model = '''
enum Mood { calm, busy }

extension type const Count(int value) implements Object {}
extension type const Ratio(double value) implements Object {}
extension type const Flag(bool value) implements Object {}
extension type const Label(String value) implements Object {}
extension type const Stamp(DateTime value) implements Object {}
extension type const Span(Duration value) implements Object {}
extension type const Bytes(Uint8List value) implements Object {}
extension type const Feeling(Mood value) implements Object {}
extension type Hidden._(int value) implements Object {}

@Table()
final class Note {
  const Note({
    required this.id, required this.a, required this.b, required this.c,
    required this.d, required this.e, required this.f, required this.g,
    required this.h, required this.wa, required this.wb, required this.wc,
    required this.wd, required this.we, required this.wf, required this.wg,
    required this.wh, required this.hidden,
    this.na, this.nb, this.nc, this.nd, this.ne, this.nf, this.ng, this.nh,
    this.nwa, this.nwb, this.nwc, this.nwd, this.nwe, this.nwf, this.nwg,
    this.nwh, this.nhidden,
  });

  final int id;
  final int a;
  final double b;
  final bool c;
  final String d;
  final DateTime e;
  final Duration f;
  final Uint8List g;
  final Mood h;
  final Count wa;
  final Ratio wb;
  final Flag wc;
  final Label wd;
  final Stamp we;
  final Span wf;
  final Bytes wg;
  final Feeling wh;
  final Hidden hidden;
  final int? na;
  final double? nb;
  final bool? nc;
  final String? nd;
  final DateTime? ne;
  final Duration? nf;
  final Uint8List? ng;
  final Mood? nh;
  final Count? nwa;
  final Ratio? nwb;
  final Flag? nwc;
  final Label? nwd;
  final Stamp? nwe;
  final Span? nwf;
  final Bytes? nwg;
  final Feeling? nwh;
  final Hidden? nhidden;
}
''';
    const usage = '''
import 'package:app/all_types/database.tables.g.dart';
import 'package:app/all_types/note.dart';

void use(NotesTables database) {
  database.notes.where((o) => o.wa.gt(const Count(1))..wb.lt(const Ratio(2))
    ..wc.eq(const Flag(true))..wd.startsWith('a')..nwe.isNotNull()
    ..wf.between(low: const Span(Duration.zero), high: const Span(Duration(days: 1)))
    ..wh.isIn(const [Feeling(Mood.calm)])..nwa.isNull()..nwd.contains('x')
    ..nwe.gte(Stamp(DateTime(2000)))..nhidden.eq(null)).get();
  database.notes.where((o) => o.id.eq(1)).update((o) => o.wa(const Count(2))
    ..nwa(null)..incrementA(1)..incrementB(0.5)..incrementNa(1)
    ..incrementNb(0.5)..nwh(const Feeling(Mood.busy)));
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'all_types',
      files: files(scenario: 'all_types', model: model),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    expect(schemaOf(database: database).where((line) => line.contains('column')), hasLength(35));
  });

  test('a type alias of an int and of an enum is the type it names', () async {
    // Arrange
    const model = '''
enum Mood { calm, busy }

typedef Count = int;
typedef Feeling = Mood;

@Table()
final class Note {
  const Note({required this.id, required this.count, this.feeling});

  final int id;
  final Count count;
  final Feeling? feeling;
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'alias',
      files: files(scenario: 'alias', model: model),
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(outcome.code, contains('row.nullableEnumeration(index: 2, choices: Mood.values)'));
  });

  test('an extension type over an extension type is refused', () async {
    // Arrange
    const model = '''
extension type const Id(int value) implements Object {}
extension type const NoteId(Id value) implements Object {}

@Table()
final class Note {
  const Note({required this.id});

  @PrimaryKey()
  final NoteId id;
}
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'nested',
      files: files(scenario: 'nested', model: model),
    );

    // Assert
    expect(
      outcome.error,
      allOf(
        contains(
          'The field "id" of Note has the type NoteId, an extension '
          'type over Id, which the tables cannot keep',
        ),
        contains('an extension type over one of them'),
      ),
    );
  });

  test('a type no column holds is refused, with its name', () async {
    // Arrange
    final types = ['num', 'BigInt', 'Uri', 'Object?', 'dynamic', 'Set<int>'];

    // Act
    final outcomes = [
      for (final type in types)
        await fixture.build(
          scenario: 'refused_${types.indexOf(type)}',
          files: files(
            scenario: 'refused_${types.indexOf(type)}',
            model:
                '''
@Table()
final class Note {
  const Note({required this.id, required this.value});

  final int id;
  final $type value;
}
''',
          ),
        ),
    ];

    // Assert
    for (var index = 0; index < types.length; index++) {
      expect(outcomes[index].error, contains('The field "value" of Note has the type ${types[index]}'));
    }
  });

  test('an enum whose values are SQL words or hold a dollar is kept by '
      'name', () async {
    // Arrange
    const model = r'''
enum Word { select, from, where, order, group, $dollar, a$b }

@Table()
final class Note {
  const Note({required this.id, this.word = Word.$dollar, this.other = Word.a$b});

  final int id;
  final Word word;
  final Word? other;
}
''';
    const usage = '''
import 'package:app/enum_words/database.tables.g.dart';
import 'package:app/enum_words/note.dart';

final NoteDraft draft = NoteDraft();
final Word word = draft.word;
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'enum_words',
      files: files(scenario: 'enum_words', model: model),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    database.execute('INSERT INTO notes_notes DEFAULT VALUES');
    final row = database.select('SELECT word, other FROM notes_notes').single;
    expect(row['word'], r'$dollar');
    expect(row['other'], r'a$b');
  });

  test('every kind of constant default reads back from SQLite as Dart '
      'writes it', () async {
    // Arrange
    const model = r'''
enum Mood { calm, busy }

extension type const Label(String value) implements Object {}
extension type Hidden._(int value) implements Object {}

const int kLimit = 42;

@Table()
final class Note {
  const Note({
    required this.id,
    this.negative = -5,
    this.largest = 9223372036854775807,
    this.smallest = -9223372036854775808,
    this.limit = kLimit,
    this.ratio = -1.5,
    this.huge = 1e300,
    this.tiny = double.minPositive,
    this.whole = 2,
    this.flag = true,
    this.quoted = 'it\'s "quoted" \\ \$5',
    this.lines = 'a\nb\tc',
    this.carriage = 'a\rb',
    this.unicode = 'é ß İ 😀',
    this.empty = '',
    this.mood = Mood.busy,
    this.wait = const Duration(days: -1, microseconds: 3),
    this.label = const Label('x\'y'),
    this.maybe = 7,
    this.nothing = null,
  });

  final int id;
  final int negative;
  final int largest;
  final int smallest;
  final int limit;
  final double ratio;
  final double huge;
  final double tiny;
  final double whole;
  final bool flag;
  final String quoted;
  final String lines;
  final String carriage;
  final String unicode;
  final String empty;
  final Mood mood;
  final Duration wait;
  final Label label;
  final int? maybe;
  final int? nothing;
}
''';
    const usage = '''
import 'package:app/defaults/database.tables.g.dart';
import 'package:app/defaults/note.dart';

final NoteDraft draft = NoteDraft();
final List<Object?> values = [draft.negative, draft.carriage, draft.label];
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'defaults',
      files: files(scenario: 'defaults', model: model),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);
    database.execute('INSERT INTO notes_notes DEFAULT VALUES');
    final row = database.select('SELECT * FROM notes_notes').single;
    expect(row['negative'], -5);
    expect(row['largest'], 9223372036854775807);
    expect(row['smallest'], -9223372036854775808);
    expect(row['limit'], 42);
    expect(row['ratio'], -1.5);
    expect(row['huge'], 1e300);
    expect(row['tiny'], double.minPositive);
    expect(row['whole'], 2.0);
    expect(row['flag'], 1);
    expect(row['quoted'], 'it\'s "quoted" \\ \$5');
    expect(row['lines'], 'a\nb\tc');
    expect(row['carriage'], 'a\rb');
    expect(row['unicode'], 'é ß İ 😀');
    expect(row['empty'], '');
    expect(row['mood'], 'busy');
    expect(row['wait'], const Duration(days: -1, microseconds: 3).inMicroseconds);
    expect(row['label'], "x'y");
    expect(row['maybe'], 7);
    expect(row['nothing'], isNull);
  });

  test('a default of an extension type without a public constructor '
      'compiles', () async {
    // Arrange
    const model = '''
extension type const Hidden._(int value) implements Object {
  static const Hidden one = Hidden._(1);
}

@Table()
final class Note {
  const Note({required this.id, this.hidden = Hidden.one});

  final int id;
  final Hidden hidden;
}
''';
    const usage = '''
import 'package:app/hidden_default/database.tables.g.dart';
import 'package:app/hidden_default/note.dart';

final Hidden hidden = const NoteDraft().hidden;
''';

    // Act
    final outcome = await fixture.build(
      scenario: 'hidden_default',
      files: files(scenario: 'hidden_default', model: model),
      usage: usage,
    );

    // Assert
    expect(outcome.error, isNull, reason: '$outcome');
    expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    expect(outcome.code, contains('DEFAULT 1'));
  });

  test('a default SQLite cannot keep is refused', () async {
    // Arrange
    String model(String defaultValue) =>
        '''
@Table()
final class Note {
  const Note({required this.id, this.ratio = $defaultValue});

  final int id;
  final double ratio;
}
''';

    // Act
    final nul = await fixture.build(
      scenario: 'nul_default',
      files: files(
        scenario: 'nul_default',
        model: r'''
@Table()
final class Note {
  const Note({required this.id, this.text = 'a\u0000b'});

  final int id;
  final String text;
}
''',
      ),
    );
    final nan = await fixture.build(
      scenario: 'nan_default',
      files: files(scenario: 'nan_default', model: model('double.nan')),
    );
    final infinity = await fixture.build(
      scenario: 'infinity_default',
      files: files(scenario: 'infinity_default', model: model('double.infinity')),
    );

    // Assert
    expect(nul.error, contains('holds a NUL character'));
    expect(
      nan.error,
      contains(
        'has a default value the generated draft '
        'cannot copy',
      ),
    );
    expect(
      infinity.error,
      contains(
        'has a default value the generated '
        'draft cannot copy',
      ),
    );
  });

  test('a large blob and an empty one are plain values of a blob column', () async {
    // Arrange
    const model = '''
@Table()
final class Note {
  const Note({required this.id, required this.bytes});

  final int id;
  final Uint8List bytes;
}
''';
    final outcome = await fixture.build(
      scenario: 'blob',
      files: files(scenario: 'blob', model: model),
    );
    final database = replayed(history: outcome.history!);
    addTearDown(database.close);

    // Act
    database
      ..execute('INSERT INTO notes_notes (bytes) VALUES (?)', [Uint8List(0)])
      ..execute('INSERT INTO notes_notes (bytes) VALUES (?)', [Uint8List(1 << 20)]);

    // Assert
    final rows = database.select('SELECT length(bytes) AS size FROM notes_notes');
    expect(rows.map((row) => row['size']).toList(), [0, 1 << 20]);
  });
}
