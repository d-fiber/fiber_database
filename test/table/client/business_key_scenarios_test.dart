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
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await openCatalog(leases);
  });

  tearDown(() => leases.releaseAll());

  group('upsert on a business key', () {
    test('a unique column replaces the row that holds its value, keeping '
        'its key', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final first = novelOf(db: db, writer: hugo, title: 'Old', isbn: '978-2-07-036024-5');

      // Act
      final second = db.novels
          .upsertBy(
            draft: NovelDraft(title: 'New', writer: hugo, isbn: '978-2-07-036024-5'),
            onConflict: (o) => [o.isbn],
          )
          .orThrow();
      final third = db.novels
          .upsertBy(
            draft: NovelDraft(title: 'Other', writer: hugo, isbn: '978-0-00-000000-1'),
            onConflict: (o) => [o.isbn],
          )
          .orThrow();

      // Assert
      expect(second.id, first.id);
      expect(second.title, 'New');
      expect(third.id, isNot(first.id));
      expect(db.novels.all.count(), 2);
    });

    test('a unique group replaces the row that holds its values', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      final first = novelOf(db: db, writer: hugo, title: 'Notre-Dame', pages: 10);

      // Act
      final second = db.novels
          .upsertBy(
            draft: NovelDraft(title: 'Notre-Dame', writer: hugo, pages: 500),
            onConflict: (o) => [o.title, o.writer.id],
          )
          .orThrow();

      // Assert
      expect(second.id, first.id);
      expect(second.pages, 500);
    });

    test('columns no unique index covers are refused', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');

      // Act
      void upsert() => db.novels.upsertBy(
        draft: NovelDraft(title: 'x', writer: hugo),
        onConflict: (o) => [o.pages],
      );

      // Assert
      expect(upsert, throwsA(isA<DatabaseNotUniqueError>()));
    });

    test('an upsert on a business key of a table whose key is a UUID keeps '
        'the key stored', () {
      // Arrange
      final label = db.labels.insert(const LabelDraft('x')).orThrow();

      // Act
      final again = db.labels.upsertBy(draft: const LabelDraft('x'), onConflict: (o) => [o.name]).orThrow();

      // Assert
      expect(again.id, label.id);
    });
  });

  group('soft delete', () {
    test('a deleted row leaves the reads, is read as trashed, comes back '
        'with restore and goes for good with purge', () {
      // Arrange
      final memos = db.memos.insertAll(const [MemoDraft('a'), MemoDraft('b'), MemoDraft('c')]).orThrow();

      // Act
      final deleted = db.memos.delete(memos[0]).orThrow();
      final again = db.memos.delete(memos[0]).orThrow();
      final live = db.memos.all.get();
      final trashed = db.memos.trashed.get();
      final restored = db.memos.restore(memos[0].id).orThrow();
      db.memos.where((o) => o.text.eq('b')).delete().orThrow();
      final purged = db.memos.purge(memos[1].id).orThrow();

      // Assert
      expect(deleted, 1);
      expect(again, 0);
      expect(live.map((memo) => memo.text), ['b', 'c']);
      expect(trashed.single.text, 'a');
      expect(restored, 1);
      expect(purged, 1);
      expect(db.memos.all.get().map((memo) => memo.text), ['a', 'c']);
      expect(countRows(database: db.database, table: 'catalog_memos'), 2);
    });

    test('find, count and exists leave the deleted rows out, and a delete '
        'of trashed deletes them for good', () {
      // Arrange
      final memo = db.memos.insert(const MemoDraft('a')).orThrow();
      db.memos.delete(memo).orThrow();

      // Act
      final found = db.memos.find(memo.id);
      final count = db.memos.all.count();
      final isExisting = db.memos.all.exists();
      final purged = db.memos.trashed.delete().orThrow();

      // Assert
      expect(found, isNull);
      expect(count, 0);
      expect(isExisting, isFalse);
      expect(purged, 1);
      expect(countRows(database: db.database, table: 'catalog_memos'), 0);
    });

    test('a table without soft delete has no trashed row, and restore '
        'answers 0', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');

      // Act
      final trashed = db.writers.trashed.get();
      final restored = db.writers.restore(writer.id).orThrow();

      // Assert
      expect(trashed, isEmpty);
      expect(restored, 0);
    });
  });

  group('expiry', () {
    test('the rows older than the expiry leave the reads and are purged', () {
      // Arrange
      db.visits.insertAll(const [VisitDraft('a'), VisitDraft('b')]).orThrow();
      final old = DateTime.now().subtract(const Duration(days: 8)).microsecondsSinceEpoch;
      db.database.execute("UPDATE catalog_visits SET created_at = ? WHERE page = 'a'", [old]);

      // Act
      final visible = db.visits.all.get();
      final counted = db.visits.all.count();
      final purged = db.visits.purgeExpired();

      // Assert
      expect(visible.single.page, 'b');
      expect(counted, 1);
      expect(purged, 1);
      expect(countRows(database: db.database, table: 'catalog_visits'), 1);
    });

    test('opening the tables purges the expired rows', () async {
      // Arrange
      final old = DateTime.now().subtract(const Duration(days: 9)).microsecondsSinceEpoch;
      db.database.execute('INSERT INTO catalog_visits (page, created_at) VALUES (?, ?)', ['old', old]);

      // Act
      final again = await CatalogTables.open();
      leases.track(again.lease);

      // Assert
      expect(countRows(database: db.database, table: 'catalog_visits'), 0);
    });

    test('a purge deletes in batches every expired row', () {
      // Arrange
      final old = DateTime.now().subtract(const Duration(days: 30)).microsecondsSinceEpoch;
      db.database.execute('BEGIN');
      for (var index = 0; index < 1203; index++) {
        db.database.execute('INSERT INTO catalog_visits (page, created_at) VALUES (?, ?)', ['p$index', old]);
      }
      db.database.execute('COMMIT');

      // Act
      final purged = db.visits.purgeExpired();

      // Assert
      expect(purged, 1203);
    });
  });
}
