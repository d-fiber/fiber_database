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

import '../../support/scenario_support.dart';
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog/novel.dart';
import '../../support/tables/catalog/writer.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;
  late Writer writer;

  setUp(() async {
    leases = LeaseTracker();
    db = await openCatalog(leases);
    writer = writerOf(db: db, name: 'Hugo');
  });

  tearDown(() => leases.releaseAll());

  Novel novel(String title) => novelOf(db: db, writer: writer, title: title);

  List<String> search(String text) => [for (final novel in db.novels.search(text).get()) novel.title];

  group('the words of the text', () {
    test('an accent typed as a letter and a combining mark finds the same '
        'rows as the accented letter, in the text and in the rows', () {
      // Arrange
      novel('École du soir');
      novel('École du matin');

      // Act
      final composed = search('école');
      final decomposed = search('école');
      final plain = search('ecole');

      // Assert
      expect(composed, hasLength(2));
      expect(decomposed, hasLength(2));
      expect(plain, hasLength(2));
    });

    test('a word of Devanagari or Thai, whose vowel signs are marks, stays '
        'one word and finds only its rows', () {
      // Arrange
      novel('नमस्ते दुनिया');
      novel('नमक');
      novel('ภาษาไทย');
      novel('ภา');

      // Act
      final hindi = search('नमस्ते');
      final thai = search('ภาษา');

      // Assert
      expect(hindi, ['नमस्ते दुनिया']);
      expect(thai, ['ภาษาไทย']);
    });

    test('punctuation splits the words, the underscore and the dash '
        'included', () {
      // Arrange
      novel('foo_bar baz-qux');

      // Act
      final results = [
        search('foo_bar'),
        search('bar'),
        search('baz-qux'),
        search('qux'),
        search('-baz'),
        search('baz.qux'),
      ];

      // Assert
      expect(results, everyElement(['foo_bar baz-qux']));
    });

    test('a text without spaces, as in Japanese, is one word: its start is '
        'found and its middle is not', () {
      // Arrange
      novel('東京タワー');

      // Act
      final start = search('東京');
      final middle = search('タワー');

      // Assert
      expect(start, ['東京タワー']);
      expect(middle, isEmpty);
    });

    test('a text with only the syntax of FTS5 finds nothing and never '
        'throws', () {
      // Arrange
      novel('Notre-Dame de Paris');

      // Act
      final results = [
        for (final text in [
          '*',
          '"',
          '""',
          '(',
          ')',
          ':',
          '^',
          '+',
          '-',
          'NEAR(',
          'AND',
          'OR NOT',
          '',
          '   ',
          '\u0000',
        ])
          search(text),
      ];

      // Assert
      expect(results, everyElement(isEmpty));
    });

    test('a column filter, a NEAR group and a quoted phrase are plain '
        'words', () {
      // Arrange
      novel('title: near paris');
      novel('Paris');

      // Act
      final column = search('title:paris');
      final near = search('NEAR(paris title)');
      final quoted = search('"paris" OR "london"');

      // Assert
      expect(column, ['title: near paris']);
      expect(near, ['title: near paris']);
      expect(quoted, isEmpty);
    });

    test('every word of the text must start a word of the row, in any '
        'order', () {
      // Arrange
      novel('Les Misérables');
      novel('Les Contemplations');

      // Act
      final both = search('mis les');
      final one = search('les con');
      final none = search('les zzz');

      // Assert
      expect(both, ['Les Misérables']);
      expect(one, ['Les Contemplations']);
      expect(none, isEmpty);
    });

    test('a word of five thousand letters finds nothing', () {
      // Arrange
      novel('a');

      // Act
      final rows = search('a' * 5000);

      // Assert
      expect(rows, isEmpty);
    });
  });

  group('the index', () {
    test('follows an update of the field, a delete by a filter and an '
        'update by a filter', () {
      // Arrange
      final first = novel('Alpha');
      novel('Beta');
      novel('Gamma');

      // Act
      db.novels.update(first.copyWith(title: 'Delta')).orThrow();
      db.novels.where((o) => o.title.eq('Beta')).delete().orThrow();
      db.novels.where((o) => o.title.eq('Gamma')).update((o) => o.title('Epsilon')).orThrow();

      // Assert
      expect(search('alpha'), isEmpty);
      expect(search('delta'), ['Delta']);
      expect(search('beta'), isEmpty);
      expect(search('gamma'), isEmpty);
      expect(search('epsilon'), ['Epsilon']);
    });

    test('follows an upsert of an existing row and an import of a backup', () {
      // Arrange
      final first = novel('Alpha');
      final backup = db.exportJson();
      db.novels.upsert(first.copyWith(title: 'Omega')).orThrow();
      final afterUpsert = [search('alpha'), search('omega')];

      // Act
      db.importJson(backup);

      // Assert
      expect(afterUpsert, [
        isEmpty,
        ['Omega'],
      ]);
      expect(search('alpha'), ['Alpha']);
      expect(search('omega'), isEmpty);
    });

    test('takes a where on a related row, an offset and a count within the '
        'limit', () {
      // Arrange
      final sand = writerOf(db: db, name: 'Sand');
      novel('Paris one');
      novel('Paris two');
      novelOf(db: db, writer: sand, title: 'Paris three');

      // Act
      final bySand = db.novels.search('paris').where((o) => o.writer.name.eq('Sand')).get();
      final count = db.novels.search('paris').limit(2).count();
      final skipped = db.novels.search('paris').offset(2).get();
      final none = db.novels.search('paris').limit(0).first();

      // Assert
      expect(bySand.single.title, 'Paris three');
      expect(count, 2);
      expect(skipped, hasLength(1));
      expect(none, isNull);
    });
  });
}
