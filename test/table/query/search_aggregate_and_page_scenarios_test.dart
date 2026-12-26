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

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog/genre.dart';
import '../../support/tables/catalog/memo.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  group('search', () {
    test('a search ranks the rows, ignores the case and the accents, and '
        'matches the start of words', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'Notre-Dame de Paris');
      novelOf(db: db, writer: hugo, title: "L'École des femmes");
      novelOf(db: db, writer: hugo, title: 'Paris, Paris, Paris');

      // Act
      final paris = db.novels.search('paris').get();
      final ecole = db.novels.search('ECOL').get();
      final none = db.novels.search('london').get();
      final empty = db.novels.search('  !! ').get();

      // Assert
      expect(paris.map((novel) => novel.title), ['Paris, Paris, Paris', 'Notre-Dame de Paris']);
      expect(ecole.single.title, "L'École des femmes");
      expect(none, isEmpty);
      expect(empty, isEmpty);
    });

    test('a search follows the updates and the deletes, and takes a where, '
        'a limit and a count', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sand = writerOf(db: db, name: 'Sand');
      final novel = novelOf(db: db, writer: hugo, title: 'Old title');
      novelOf(db: db, writer: sand, title: 'Old house');

      // Act
      db.novels.update(novel.copyWith(title: 'New title')).orThrow();
      final old = db.novels.search('old').get();
      final fresh = db.novels.search('new').where((o) => o.writer.id.eq(hugo.id)).get();
      final counted = db.novels.search('title house').count();
      db.novels.key(novel.id).delete().orThrow();

      // Assert
      expect(old.single.title, 'Old house');
      expect(fresh.single.title, 'New title');
      expect(counted, 0);
      expect(db.novels.search('new').get(), isEmpty);
      expect(db.novels.search('o').limit(1).get(), hasLength(1));
      expect(db.novels.search('o').first()?.title, 'Old house');
    });

    test('a quote or an operator of FTS5 in the text is a word, never a '
        'syntax error', () {
      // Arrange
      novelOf(
        db: db,
        writer: writerOf(db: db, name: 'Hugo'),
        title: 'NEAR AND OR',
      );

      // Act
      final found = db.novels.search('"near" AND (or').get();

      // Assert
      expect(found.single.title, 'NEAR AND OR');
    });

    test('a stream of a search reads again after a write', () async {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sizes = <int>[];
      final subscription = db.novels.search('paris').stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      novelOf(db: db, writer: hugo, title: 'Paris');
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 1]);
    });
  });

  group('aggregates and groups', () {
    test('sum, avg, min and max read the numbers of the rows of the query', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'a');
      novelOf(db: db, writer: hugo, title: 'b', pages: 300);
      novelOf(
        db: db,
        writer: writerOf(db: db, name: 'Sand'),
        title: 'c',
        pages: 50,
      );

      // Act
      final query = db.novels.where((o) => o.writer.id.eq(hugo.id));
      final sum = query.sum((o) => o.pages);
      final avg = query.avg((o) => o.pages);
      final min = query.min((o) => o.pages);
      final max = db.novels.all.max((o) => o.title);
      final empty = db.novels.where((o) => o.pages.gt(1000));

      // Assert
      expect(sum, 400);
      expect(avg, 200.0);
      expect(min, 100);
      expect(max, 'c');
      expect(empty.sum((o) => o.pages), 0);
      expect(empty.avg((o) => o.pages), isNull);
      expect(empty.min((o) => o.pages), isNull);
    });

    test('groups are counted, summed, narrowed by having, ordered and '
        'limited', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sand = writerOf(db: db, name: 'Sand');
      final zola = writerOf(db: db, name: 'Zola');
      for (var index = 0; index < 3; index++) {
        novelOf(db: db, writer: hugo, title: 'h$index');
      }
      novelOf(db: db, writer: sand, title: 's', pages: 50);
      novelOf(db: db, writer: zola, title: 'z0', pages: 10);
      novelOf(db: db, writer: zola, title: 'z1', pages: 10);

      // Act
      final counts = db.novels.groupBy((o) => o.writer.id).count().orderByValue(SortOrder.descending).get();
      final prolific = db.novels.groupBy((o) => o.writer.name).count().having((n) => n.gte(2)).orderByKey().get();
      final pages = db.novels
          .groupBy((o) => o.writer.name)
          .sum((o) => o.pages)
          .orderByValue(SortOrder.descending)
          .limit(1)
          .get();
      final longest = db.novels.groupBy((o) => o.genre).max((o) => o.pages).get();

      // Assert
      expect(counts.first, Group(key: hugo.id, value: 3));
      expect(prolific, [const Group(key: 'Hugo', value: 3), const Group(key: 'Zola', value: 2)]);
      expect(pages, [const Group(key: 'Hugo', value: 300)]);
      expect(longest, [const Group<Genre, int?>(key: Genre.novel, value: 100)]);
    });

    test('a group of a filtered query reads only its rows', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'a');
      novelOf(db: db, writer: hugo, title: 'b', pages: 900);

      // Act
      final groups = db.novels.where((o) => o.pages.gt(500)).groupBy((o) => o.writer.id).avg((o) => o.pages).get();

      // Assert
      expect(groups, [Group<int, double?>(key: hugo.id, value: 900)]);
    });
  });

  group('projections', () {
    test('select reads one column, select2 and select3 several, in the '
        'order of the query', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'b', pages: 2);
      novelOf(db: db, writer: hugo, title: 'a', pages: 1);

      // Act
      final titles = db.novels.order(column: (o) => o.title).select((o) => o.title).get();
      final pairs = db.novels
          .order(column: (o) => o.pages)
          .select2(first: (o) => o.title, second: (o) => o.writer.name)
          .get();
      final first = db.novels
          .order(column: (o) => o.title)
          .select3(first: (o) => o.title, second: (o) => o.pages, third: (o) => o.genre)
          .first();

      // Assert
      expect(titles, ['a', 'b']);
      expect(pairs, [const Selected2(first: 'a', second: 'Hugo'), const Selected2(first: 'b', second: 'Hugo')]);
      expect(first, const Selected3(first: 'a', second: 1, third: Genre.novel));
    });

    test('a projection streams its table', () async {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final seen = <List<String>>[];
      final subscription = db.novels.order(column: (o) => o.title).select((o) => o.title).stream().listen(seen.add);
      await pumpEventQueue();

      // Act
      novelOf(db: db, writer: hugo, title: 'x');
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, [
        <String>[],
        ['x'],
      ]);
    });
  });

  group('pages', () {
    test('the pages go through every row once, while rows are written and '
        'deleted between two pages', () {
      // Arrange
      final memos = db.memos.all.insert([for (var index = 0; index < 25; index++) MemoDraft('$index')]).orThrow();
      final seen = <String>[];
      TablePageRequest? request = const TablePageRequest(size: 10);

      // Act
      var pages = 0;
      while (request != null) {
        final page = db.memos.all.page(request);
        seen.addAll(page.items.map((memo) => memo.text));
        if (pages == 0) {
          db.memos.key(memos[1].id).delete().orThrow();
          db.memos.insert(const MemoDraft('late')).orThrow();
        }
        pages++;
        request = page.next;
      }

      // Assert
      expect(pages, 3);
      expect(seen.take(10), [for (var index = 0; index < 10; index++) '$index']);
      expect(seen.skip(10), [for (var index = 10; index < 25; index++) '$index', 'late']);
    });

    test('a page of a filtered query and the last page', () {
      // Arrange
      db.memos.all.insert([for (var index = 0; index < 5; index++) MemoDraft(index.isEven ? 'even' : 'odd')]).orThrow();

      // Act
      final page = db.memos.where((o) => o.text.eq('even')).page(const TablePageRequest(size: 3));

      // Assert
      expect(page.items, hasLength(3));
      expect(page.isMoreAvailable, isFalse);
      expect(page.next, isNull);
    });

    test('a page of a query narrowed by a limit or an offset is refused', () {
      // Arrange
      db.memos.all.insert([for (var index = 0; index < 20; index++) MemoDraft('memo $index')]).orThrow();

      // Act
      TablePage<Memo> limited() => db.memos.all.limit(3).page(const TablePageRequest(size: 10));
      TablePage<Memo> skipped() => db.memos.all.offset(3).page(const TablePageRequest(size: 10));

      // Assert
      expect(limited, throwsStateError);
      expect(skipped, throwsStateError);
    });
  });
}
