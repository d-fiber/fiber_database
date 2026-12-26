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
import '../../support/tables/catalog/novel_label.dart';
import '../../support/tables/catalog/shelf.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  group('reverse relations', () {
    test('the rows of the reverse relation are a query of their table', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sand = writerOf(db: db, name: 'Sand');
      novelOf(db: db, writer: hugo, title: 'Notre-Dame', pages: 500);
      novelOf(db: db, writer: hugo, title: 'Les Misérables', pages: 1500);
      novelOf(db: db, writer: sand, title: 'Indiana');

      // Act
      final titles = db.writers
          .novelsOf(hugo)
          .order(column: (o) => o.pages, isDescending: true)
          .select((o) => o.title)
          .get();

      // Assert
      expect(titles, ['Les Misérables', 'Notre-Dame']);
    });

    test('including loads the rows of the relation of each row in one more '
        'statement, an empty list when it has none', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sand = writerOf(db: db, name: 'Sand');
      writerOf(db: db, name: 'Nobody');
      novelOf(db: db, writer: hugo, title: 'Notre-Dame');
      novelOf(db: db, writer: sand, title: 'Indiana');
      novelOf(db: db, writer: hugo, title: 'Les Misérables');

      // Act
      final writers = db.writers.order(column: (o) => o.name).including((o) => o.novels).get();

      // Assert
      expect(
        [
          for (final Included(:value, :items) in writers)
            '${value.name}: ${items.map((novel) => novel.title).join(', ')}',
        ],
        ['Hugo: Notre-Dame, Les Misérables', 'Nobody: ', 'Sand: Indiana'],
      );
      expect(writers.first.items.first.writer.name, 'Hugo');
    });

    test('including answers the first row, the one row, and refuses '
        'several for one', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      writerOf(db: db, name: 'Sand');
      novelOf(db: db, writer: hugo, title: 'Notre-Dame');

      // Act
      final first = db.writers.order(column: (o) => o.name).including((o) => o.novels).first();
      final one = db.writers.where((o) => o.id.eq(hugo.id)).including((o) => o.novels).one();

      // Assert
      expect(first?.value.name, 'Hugo');
      expect(one?.items.single.title, 'Notre-Dame');
      expect(() => db.writers.all.including((o) => o.novels).one(), throwsA(isA<DatabaseManyRowsError>()));
    });

    test('any keeps the rows one row of the relation of which meets the '
        'condition', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sand = writerOf(db: db, name: 'Sand');
      novelOf(db: db, writer: hugo, title: 'Les Misérables', pages: 1500);
      novelOf(db: db, writer: sand, title: 'Indiana', pages: 300);

      // Act
      final long = db.writers.where((o) => o.novels.any((n) => n.pages.gt(1000))).get();

      // Assert
      expect(long.map((writer) => writer.name), ['Hugo']);
    });

    test('a stream with including reads again for a write of either table', () async {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final sizes = <int>[];
      final subscription = db.writers.all
          .including((o) => o.novels)
          .stream()
          .listen((rows) => sizes.add(rows.single.items.length));
      await pumpEventQueue();

      // Act
      novelOf(db: db, writer: hugo, title: 'Notre-Dame');
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 1]);
    });
  });

  group('lazy references', () {
    test('a Ref keeps the key, loads on demand, and allows a model that '
        'refers to itself', () {
      // Arrange
      final root = db.shelves.insert(const ShelfDraft(name: 'root')).orThrow();
      final child = db.shelves.insert(ShelfDraft(name: 'child', parent: root.ref)).orThrow();

      // Act
      final parent = child.parent!.get(db);
      final resolved = db.shelves.key(child.parent!.id).get();
      final children = db.shelves.shelvesAsParentOf(root).get();

      // Assert
      expect(child.parent!.id, root.id);
      expect(parent?.name, 'root');
      expect(resolved?.name, 'root');
      expect(children.map((shelf) => shelf.name), ['child']);
      expect(child.parent, root.ref);
    });

    test('a Ref that names no row is refused, and its onDelete cascades', () {
      // Arrange
      final root = db.shelves.insert(const ShelfDraft(name: 'root')).orThrow();
      final child = db.shelves.insert(ShelfDraft(name: 'child', parent: root.ref)).orThrow();
      db.shelves.insert(ShelfDraft(name: 'grandchild', parent: child.ref));

      // Act
      final orphan = db.shelves.insert(const ShelfDraft(name: 'orphan', parent: Ref<Shelf>('missing')));
      final deleted = db.shelves.key(root.id).delete();

      // Assert
      expect((orphan as Rejected<Shelf>).conflict, WriteConflict.foreignKey);
      expect(deleted.orThrow(), 1);
      expect(db.shelves.all.count(), 0);
    });

    test('a query compares a Ref, and its absence', () {
      // Arrange
      final root = db.shelves.insert(const ShelfDraft(name: 'root')).orThrow();
      db.shelves.insert(ShelfDraft(name: 'a', parent: root.ref));

      // Act
      final tops = db.shelves.where((o) => o.parent.isNull()).get();
      final under = db.shelves.where((o) => o.parent.eq(root.ref)).get();

      // Assert
      expect(tops.single.name, 'root');
      expect(under.single.name, 'a');
    });
  });

  group('link models', () {
    test('the rows reached through a link model follow the order of the '
        'links', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final novel = novelOf(db: db, writer: hugo, title: 'Notre-Dame');
      final other = novelOf(db: db, writer: hugo, title: 'Les Misérables');
      final labels = db.labels.all.insert(const [LabelDraft('b'), LabelDraft('a'), LabelDraft('c')]).orThrow();
      db.novelLabels.all.insert([
        NovelLabel(novel: novel, label: labels[0], addedAt: DateTime.utc(2026, 3)),
        NovelLabel(novel: novel, label: labels[1], addedAt: DateTime.utc(2026)),
        NovelLabel(novel: other, label: labels[2], addedAt: DateTime.utc(2026, 2)),
      ]).orThrow();

      // Act
      final ordered = db.novels.labelsOf(novel).order(column: (o) => o.addedAt).get();
      final newest = db.novels.labelsOf(novel).order(column: (o) => o.addedAt, isDescending: true).limit(1).get();
      final novels = db.labels.novelsOf(labels[2]).get();

      // Assert
      expect(ordered.map((label) => label.name), ['a', 'b']);
      expect(newest.single.name, 'b');
      expect(novels.single.title, 'Les Misérables');
      expect(db.novels.labelsOf(novel).count(), 2);
      expect(db.novels.labelsOf(novel).links().map((link) => link.addedAt.month), unorderedEquals([1, 3]));
    });

    test('the links are filtered on their data', () {
      // Arrange
      final novel = novelOf(
        db: db,
        writer: writerOf(db: db, name: 'Hugo'),
        title: 'Notre-Dame',
      );
      final labels = db.labels.all.insert(const [LabelDraft('old'), LabelDraft('new')]).orThrow();
      db.novelLabels.all.insert([
        NovelLabel(novel: novel, label: labels[0], addedAt: DateTime.utc(2020)),
        NovelLabel(novel: novel, label: labels[1], addedAt: DateTime.utc(2026)),
      ]).orThrow();

      // Act
      final recent = db.novels.labelsOf(novel).where((o) => o.addedAt.gte(DateTime.utc(2025))).get();

      // Assert
      expect(recent.single.name, 'new');
    });

    test('a link whose time is left out takes the time of the insert', () {
      // Arrange
      final novel = novelOf(
        db: db,
        writer: writerOf(db: db, name: 'Hugo'),
        title: 'Notre-Dame',
      );
      final label = db.labels.insert(const LabelDraft('x')).orThrow();
      final before = DateTime.now().toUtc();

      // Act
      db.database.execute('INSERT INTO catalog_novel_labels (novel_id, label_id) VALUES (?, ?)', [novel.id, label.id]);
      final link = db.novelLabels.all.first()!;

      // Assert
      expect(link.addedAt.isAfter(before.subtract(const Duration(seconds: 5))), isTrue);
    });
  });

  test('a per-field onDelete overrides the onDelete of the table', () {
    // Arrange
    const table = 'catalog_shelves';

    // Act
    final rows = db.database.select('SELECT * FROM pragma_foreign_key_list(?)', [table]);

    // Assert
    expect(rows.single['on_delete'], 'CASCADE');
  });
}
