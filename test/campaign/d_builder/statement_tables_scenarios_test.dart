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
import '../../support/tables/catalog/novel_label.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  Future<List<T>> readsOf<T>({required Stream<T> stream, required void Function() write}) async {
    final reads = <T>[];
    final subscription = stream.listen(reads.add);
    await pumpEventQueue();
    write();
    await pumpEventQueue();
    await subscription.cancel();
    return reads;
  }

  test('a statement in capitals that reads the table of a link model reads '
      'again after a link is written', () async {
    // Arrange
    final writer = writerOf(db: db, name: 'Sand');
    final novel = novelOf(db: db, writer: writer, title: 'Indiana');
    final label = db.labels.insert(const LabelDraft('romance')).orThrow();

    // Act
    final reads = await readsOf(
      stream: db.catalogQueries.labelCount(),
      write: () => db.novelLabels.insert(NovelLabel(novel: novel, label: label, addedAt: DateTime.utc(2026))).orThrow(),
    );

    // Assert
    expect(reads, [
      [0],
      [1],
    ]);
  });

  test('a statement that reads a view reads again after a change of the '
      'table behind the view', () async {
    // Arrange
    final writer = writerOf(db: db, name: 'Sand');
    novelOf(db: db, writer: writer, title: 'Indiana');

    // Act
    final reads = await readsOf(
      stream: db.catalogQueries.novelCounts(),
      write: () => novelOf(db: db, writer: writer, title: 'Lélia'),
    );

    // Assert
    expect(reads, [
      [1],
      [2],
    ]);
  });
}
