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
    db.novels.insertAll([
      for (var index = 0; index < 10000; index++)
        NovelDraft(title: 'Novel $index ${index.isEven ? 'paris' : 'lyon'}', writer: writer, pages: index % 700),
    ]).orThrow();
  });

  tearDown(() => leases.releaseAll());

  int millis(void Function() run) {
    final watch = Stopwatch()..start();
    run();
    final elapsed = watch.elapsedMilliseconds;
    printOnFailure('$elapsed ms');
    return elapsed;
  }

  test('a search of ten thousand rows, ranked, takes under 200 ms', () {
    // Arrange
    final search = db.novels.search('paris').limit(50);

    // Act
    late List<Object> found;
    final elapsed = millis(() => found = search.get());

    // Assert
    expect(found, hasLength(50));
    expect(elapsed, lessThan(200));
  });

  test('a group and an aggregate of ten thousand rows take under 100 ms', () {
    // Arrange
    final groups = db.novels.groupBy((o) => o.pages).count();

    // Act
    late List<Group<int, int>> read;
    final elapsed = millis(() {
      read = groups.get();
      db.novels.all.sum((o) => o.pages);
    });

    // Assert
    expect(read, hasLength(700));
    expect(elapsed, lessThan(100));
  });

  test('the pages of ten thousand rows take under 1 s', () {
    // Arrange
    db.memos.insertAll([for (var index = 0; index < 10000; index++) MemoDraft('$index')]).orThrow();
    var count = 0;

    // Act
    final elapsed = millis(() {
      TablePageRequest? request = const TablePageRequest(size: 500);
      while (request != null) {
        final page = db.memos.all.page(request);
        count += page.items.length;
        request = page.next;
      }
    });

    // Assert
    expect(count, 10000);
    expect(elapsed, lessThan(1000));
  });

  test('a thousand upserts on a business key take under 1 s', () {
    // Arrange
    final drafts = [
      for (var index = 0; index < 1000; index++) NovelDraft(title: 'Novel $index paris', writer: writer, pages: 1),
    ];

    // Act
    final elapsed = millis(() {
      db.transaction(() {
        for (final draft in drafts) {
          db.novels.upsertBy(draft: draft, onConflict: (o) => [o.writer.id, o.title]);
        }
      });
    });

    // Assert
    expect(db.novels.all.count(), 10500);
    expect(elapsed, lessThan(1000));
  });

  test('a select of one column of ten thousand rows takes under 100 ms', () {
    // Arrange
    final titles = db.novels.select((o) => o.title);

    // Act
    late List<String> read;
    final elapsed = millis(() => read = titles.get());

    // Assert
    expect(read, hasLength(10000));
    expect(elapsed, lessThan(100));
  });
}
