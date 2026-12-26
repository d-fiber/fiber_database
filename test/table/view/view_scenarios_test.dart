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
import '../../support/tables/catalog/novel_line.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  group('views', () {
    test('a view is read, filtered, ordered, counted and limited', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sand = writerOf(db: db, name: 'Sand');
      novelOf(db: db, writer: hugo, title: 'a');
      novelOf(db: db, writer: hugo, title: 'b');
      novelOf(db: db, writer: sand, title: 'c');

      // Act
      final counts = db.writerCounts.order(column: (o) => o.novels, isDescending: true).get();
      final hugos = db.writerCounts.where((o) => o.writerId.eq(hugo.id)).get();
      final first = db.writerCounts.all.order(column: (o) => o.novels).first();

      // Assert
      expect(counts.map((row) => row.novels).toList(), [2, 1]);
      expect(hugos.single.novels, 2);
      expect(first?.writerId, sand.id);
      expect(db.writerCounts.all.count(), 2);
      expect(db.writerCounts.where((o) => o.novels.gt(5)).exists(), isFalse);
      expect(db.writerCounts.all.limit(1).get(), hasLength(1));
    });

    test('a stream of a view reads again after a write of a table its query '
        'names', () async {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sizes = <int>[];
      final subscription = db.writerCounts.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      novelOf(db: db, writer: hugo, title: 'a');
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 1]);
    });
  });

  group('statements in SQL', () {
    test('a statement binds its parameters by name and reads its rows by '
        'column', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'b', pages: 500);
      final short = novelOf(db: db, writer: hugo, title: 'a', pages: 50);
      novelOf(db: db, writer: hugo, title: 'c', pages: 900);

      // Act
      final titles = db.catalogQueries.titlesOver(100);
      final line = db.catalogQueries.line(short.id);
      final none = db.catalogQueries.line(-1);

      // Assert
      expect(titles, ['b', 'c']);
      expect(line?.title, 'a');
      expect(line?.pages, 50);
      expect(none, isNull);
    });

    test('a statement binds its parameters to a limit, an offset and an '
        'arithmetic', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'a', pages: 50);
      novelOf(db: db, writer: hugo, title: 'b', pages: 500);
      novelOf(db: db, writer: hugo, title: 'c', pages: 900);
      novelOf(db: db, writer: hugo, title: 'd', pages: 300);

      // Act
      final lines = db.catalogQueries.longest(count: 2, skip: 1, factor: 2);

      // Assert
      expect([for (final NovelLine(:title, :pages) in lines) '$title $pages'], ['b 1000', 'd 600']);
    });

    test('a statement that answers a stream reads again after a write '
        'of a table it names', () async {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final seen = <List<String>>[];
      final subscription = db.catalogQueries
          .lines(writer: hugo.id, pages: 10)
          .listen((rows) => seen.add([for (final NovelLine(:title) in rows) title]));
      await pumpEventQueue();

      // Act
      novelOf(db: db, writer: hugo, title: 'x', pages: 20);
      novelOf(db: db, writer: hugo, title: 'tiny', pages: 1);
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, [
        <String>[],
        ['x'],
      ]);
    });
  });
}
