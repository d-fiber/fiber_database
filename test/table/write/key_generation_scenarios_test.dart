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
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  group('generated keys', () {
    test('a UUID key is a version 4 UUID, given at the insert, never twice', () {
      // Arrange
      final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

      // Act
      final labels = db.labels.all.insert([for (var index = 0; index < 200; index++) LabelDraft('l$index')]).orThrow();

      // Assert
      expect(labels.every((label) => uuid.hasMatch(label.id)), isTrue);
      expect(labels.map((label) => label.id).toSet(), hasLength(200));
      expect(db.labels.key(labels.first.id).get()?.name, 'l0');
    });

    test('a ULID key is 26 characters of Crockford base 32 that sort by '
        'the time of the insert', () async {
      // Arrange
      final ulid = RegExp(r'^[0-9A-HJKMNP-TV-Z]{26}$');
      final first = db.shelves.insert(const ShelfDraft(name: 'a')).orThrow();
      await Future<void>.delayed(const Duration(milliseconds: 3));

      // Act
      final second = db.shelves.insert(const ShelfDraft(name: 'b')).orThrow();

      // Assert
      expect(ulid.hasMatch(first.id), isTrue);
      expect(ulid.hasMatch(second.id), isTrue);
      expect(first.id.compareTo(second.id), lessThan(0));
    });

    test('the seed of version 1 inserted its labels once, with their UUID', () {
      // Arrange
      final query = db.labels.where((o) => o.name.eq('classic'));

      // Act
      final classic = query.get();

      // Assert
      expect(classic, hasLength(1));
      expect(classic.single.id, hasLength(36));
    });
  });

  group('composite keys', () {
    test('a link is found, updated, upserted and deleted by its key class', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');
      final novel = novelOf(db: db, writer: writer, title: 'Notre-Dame');
      final label = db.labels.insert(const LabelDraft('gothic')).orThrow();
      final at = DateTime.utc(2026, 1, 2);
      final link = db.novelLabels.insert(NovelLabel(novel: novel, label: label, addedAt: at)).orThrow();
      final key = NovelLabelKey(novel: novel.id, label: label.id);

      // Act
      final found = db.novelLabels.key(key).get();
      final later = DateTime.utc(2026, 3, 4);
      final updated = db.novelLabels.update(NovelLabel(novel: novel, label: label, addedAt: later));
      final upserted = db.novelLabels.save(NovelLabel(novel: novel, label: label, addedAt: at)).orThrow();
      final deleted = db.novelLabels.keys([key]).delete();

      // Assert
      expect(found?.addedAt, link.addedAt);
      expect(updated.orThrow(), 1);
      expect(upserted.addedAt, at);
      expect(deleted.orThrow(), 1);
      expect(db.novelLabels.key(key).get(), isNull);
      expect(key, NovelLabelKey(novel: novel.id, label: label.id));
      expect(key.hashCode, NovelLabelKey(novel: novel.id, label: label.id).hashCode);
    });

    test('a link given twice is rejected as a primary key conflict', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Sand');
      final novel = novelOf(db: db, writer: writer, title: 'Indiana');
      final label = db.labels.insert(const LabelDraft('romance')).orThrow();
      final link = NovelLabel(novel: novel, label: label, addedAt: DateTime.utc(2026));
      db.novelLabels.insert(link).orThrow();

      // Act
      final again = db.novelLabels.insert(link);

      // Assert
      expect(again, isA<Rejected<NovelLabel>>());
      expect((again as Rejected<NovelLabel>).conflict, WriteConflict.primaryKey);
    });

    test('a thousand links are deleted by their keys in chunks', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Zola');
      final novels = [for (var index = 0; index < 50; index++) novelOf(db: db, writer: writer, title: 'n$index')];
      final labels = db.labels.all.insert([for (var index = 0; index < 20; index++) LabelDraft('t$index')]).orThrow();
      final links = db.novelLabels.all.insert([
        for (final novel in novels)
          for (final label in labels) NovelLabel(novel: novel, label: label, addedAt: DateTime.utc(2026)),
      ]).orThrow();

      // Act
      final deleted = db.novelLabels
          .keys(links.map((link) => NovelLabelKey(novel: link.novel.id, label: link.label.id)).toList())
          .delete();

      // Assert
      expect(deleted.orThrow(), 1000);
      expect(db.novelLabels.all.count(), 0);
    });
  });
}
