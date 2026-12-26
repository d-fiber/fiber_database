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

  /// Inserts a visit of [page] that expires [after] from now, written by
  /// hand since the table stamps every insert with the time of now.
  void visitExpiring({required String page, required Duration after}) {
    final createdAt = DateTime.now().subtract(const Duration(days: 7)).add(after).microsecondsSinceEpoch;
    db.database.execute('INSERT INTO catalog_visits (page, created_at) VALUES (?, ?)', [page, createdAt]);
  }

  group('a row kept aside by a soft delete', () {
    late Memo kept;
    late Memo deleted;

    setUp(() {
      kept = db.memos.insert(const MemoDraft('kept')).orThrow();
      deleted = db.memos.insert(const MemoDraft('deleted')).orThrow();
      db.memos.key(deleted.id).delete().orThrow();
    });

    test('is left out of every read of the table', () {
      // Act
      final reads = <String, Object?>{
        'get': db.memos.all.get().map((m) => m.id).toList(),
        'count': db.memos.all.count(),
        'filtered count': db.memos.where((o) => o.id.gt(0)).count(),
        'limited count': db.memos.all.limit(10).count(),
        'exists': db.memos.where((o) => o.id.eq(deleted.id)).exists(),
        'first': db.memos.where((o) => o.text.eq('deleted')).first(),
        'one': db.memos.where((o) => o.text.eq('deleted')).one(),
        'find': db.memos.key(deleted.id).get(),
        'select': db.memos.all.select((o) => o.text).get(),
        'sum': db.memos.all.sum((o) => o.id),
        'max': db.memos.all.max((o) => o.id),
        'group': db.memos.groupBy((o) => o.text).count().get().length,
        'page': db.memos.page(const TablePageRequest()).items.map((m) => m.id).toList(),
      };

      // Assert
      expect(reads, {
        'get': [kept.id],
        'count': 1,
        'filtered count': 1,
        'limited count': 1,
        'exists': false,
        'first': null,
        'one': null,
        'find': null,
        'select': ['kept'],
        'sum': kept.id,
        'max': kept.id,
        'group': 1,
        'page': [kept.id],
      });
    });

    test('is read by trashed alone, and back in every read once restored', () {
      // Act
      final trashed = db.memos.trashed.get().map((m) => m.id).toList();
      final trashedCount = db.memos.trashed.count();
      db.memos.key(deleted.id).restore().orThrow();
      final after = db.memos.all.count();

      // Assert
      expect(trashed, [deleted.id]);
      expect(trashedCount, 1);
      expect(after, 2);
      expect(db.memos.trashed.count(), 0);
    });

    test('is left out of a join, on either side and as the third table', () {
      // Arrange
      final writer = writerOf(db: db, name: 'W');
      novelOf(db: db, writer: writer, title: 'deleted');
      novelOf(db: db, writer: writer, title: 'kept');

      // Act
      final first = db.memos
          .join(other: db.novels, on: (m, n) => n.title.eqColumn(m.text))
          .get()
          .map((row) => row.first.text)
          .toList();
      final second = db.novels
          .join(other: db.memos, on: (n, m) => m.text.eqColumn(n.title))
          .get()
          .map((row) => row.second.text)
          .toList();
      final left = db.novels
          .leftJoin(other: db.memos, on: (n, m) => m.text.eqColumn(n.title))
          .order(column: (n, _) => n.title)
          .get()
          .map((row) => row.second?.text)
          .toList();
      final third = db.writers
          .join(other: db.novels, on: (w, n) => n.writer.id.eqColumn(w.id))
          .join(other: db.memos, on: (_, n, m) => m.text.eqColumn(n.title))
          .get()
          .map((row) => row.third.text)
          .toList();
      final thirdLeft = db.writers
          .join(other: db.novels, on: (w, n) => n.writer.id.eqColumn(w.id))
          .leftJoin(other: db.memos, on: (_, n, m) => m.text.eqColumn(n.title))
          .order(column: (_, n, _) => n.title)
          .get()
          .map((row) => row.third?.text)
          .toList();
      final counted = db.novels
          .leftJoin(other: db.memos, on: (n, m) => m.text.eqColumn(n.title))
          .order(column: (n, _) => n.title)
          .countPerFirst()
          .map((row) => row.count)
          .toList();

      // Assert
      expect(first, ['kept']);
      expect(second, ['kept']);
      expect(left, [null, 'kept']);
      expect(third, ['kept']);
      expect(thirdLeft, [null, 'kept']);
      expect(counted, [0, 1]);
    });
  });

  group('a row past its expiry', () {
    test('is left out of every read of the table', () {
      // Arrange
      visitExpiring(page: 'old', after: const Duration(days: -1));
      db.visits.insert(const VisitDraft('new')).orThrow();

      // Act
      final reads = <String, Object?>{
        'get': db.visits.all.get().map((v) => v.page).toList(),
        'count': db.visits.all.count(),
        'exists': db.visits.where((o) => o.page.eq('old')).exists(),
        'find': db.visits.key(1).get(),
        'select': db.visits.all.select((o) => o.page).get(),
        'min': db.visits.all.min((o) => o.createdAt) != null,
        'group': db.visits.groupBy((o) => o.page).count().get().length,
        'page': db.visits.page(const TablePageRequest()).items.length,
        'join': db.visits.join(other: db.visits, on: (a, b) => b.id.eqColumn(a.id)).count(),
      };

      // Assert
      expect(reads, {
        'get': ['new'],
        'count': 1,
        'exists': false,
        'find': null,
        'select': ['new'],
        'min': true,
        'group': 1,
        'page': 1,
        'join': 1,
      });
    });

    test('leaves a query kept and run again once its time has come, a join '
        'and a stream of a join included', () async {
      // Arrange
      visitExpiring(page: 'p', after: const Duration(milliseconds: 300));
      db.memos.insert(const MemoDraft('p')).orThrow();
      final query = db.visits.all;
      final join = db.memos.join(other: db.visits, on: (m, v) => v.page.eqColumn(m.text));
      final reverse = db.visits.join(other: db.memos, on: (v, m) => m.text.eqColumn(v.page));
      final before = [query.count(), join.count(), reverse.count()];
      final sizes = <int>[];
      final subscription = join.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      await Future<void>.delayed(const Duration(milliseconds: 500));
      db.memos.insert(const MemoDraft('other')).orThrow();
      await pumpEventQueue();
      await subscription.cancel();
      final after = [query.count(), join.count(), reverse.count()];

      // Assert
      expect(before, [1, 1, 1]);
      expect(after, [0, 0, 0]);
      expect(sizes, [1, 0]);
    });
  });
}
