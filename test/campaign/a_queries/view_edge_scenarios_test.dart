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
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  test('a view of empty tables reads no row, counts 0 and has no first', () {
    // Act
    final rows = db.writerCounts.all.get();
    final count = db.writerCounts.all.count();
    final isExisting = db.writerCounts.all.exists();
    final first = db.writerCounts.all.first();

    // Assert
    expect(rows, isEmpty);
    expect(count, 0);
    expect(isExisting, isFalse);
    expect(first, isNull);
  });

  test('count, exists and first of a view read within its limit, a limit '
      'of zero included', () {
    // Arrange
    for (final name in ['A', 'B', 'C']) {
      final writer = writerOf(db: db, name: name);
      novelOf(db: db, writer: writer, title: name);
    }
    final none = db.writerCounts.all.limit(0);
    final two = db.writerCounts.all.limit(2);

    // Act
    final results = [
      none.get().length,
      none.count(),
      none.exists(),
      none.first(),
      two.count(),
      db.writerCounts.all.offset(2).count(),
      db.writerCounts.all.offset(3).exists(),
    ];

    // Assert
    expect(results, [0, 0, false, null, 2, 1, false]);
  });

  test('a view takes an isIn of more than a hundred values and several '
      'orders', () {
    // Arrange
    final writers = [
      for (final name in ['A', 'B', 'C']) writerOf(db: db, name: name),
    ];
    novelOf(db: db, writer: writers[0], title: 'x');
    novelOf(db: db, writer: writers[0], title: 'y');
    novelOf(db: db, writer: writers[1], title: 'z');
    novelOf(db: db, writer: writers[2], title: 'w');
    final keys = [for (var index = 1000; index < 1200; index++) index, writers[0].id, writers[2].id];

    // Act
    final rows = db.writerCounts
        .where((o) => o.writerId.isIn(keys))
        .order(column: (o) => o.novels, isDescending: true)
        .order(column: (o) => o.writerId)
        .get();

    // Assert
    expect([for (final row in rows) row.writerId], [writers[0].id, writers[2].id]);
  });

  test('a statement in SQL binds the bounds of int and reads no row as an '
      'empty list or a null', () {
    // Arrange
    final writer = writerOf(db: db, name: 'W');
    novelOf(db: db, writer: writer, title: 'T', pages: 10);

    // Act
    final none = db.catalogQueries.titlesOver(9223372036854775807);
    final all = db.catalogQueries.titlesOver(-9223372036854775808);
    final missing = db.catalogQueries.line(-1);
    final zero = db.catalogQueries.longest(count: 0, skip: 0, factor: 1);
    final unbounded = db.catalogQueries.longest(count: -1, skip: 0, factor: 2);

    // Assert
    expect(none, isEmpty);
    expect(all, ['T']);
    expect(missing, isNull);
    expect(zero, isEmpty);
    expect(unbounded.single.pages, 20);
  });
}
