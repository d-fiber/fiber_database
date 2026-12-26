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

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog/novel_label.dart';
import '../../support/tables/catalog/writer.dart';
import '../../support/tables/catalog_bed.dart';
import '../../support/tables/library/country.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_seed.dart';
import '../../support/tables/notes/database.tables.g.dart'
    show FolderCopyExtension, FolderDraft, NoteDraft, NotesTables;
import '../../support/tables/notes_bed.dart';

/// How many times [stream] gives rows after [write], the first rows not
/// counted.
Future<int> readsAfter<T>({required Stream<T> stream, required void Function() write}) async {
  var reads = 0;
  final subscription = stream.listen((_) => reads++);
  await pumpEventQueue();
  final first = reads;
  write();
  await pumpEventQueue();
  await subscription.cancel();
  return reads - first;
}

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.release());

  group('a query of the library follows', () {
    late LibrarySeed seed;
    late LibraryTables db;

    setUp(() async {
      seed = await LibrarySeed.seed(leases);
      db = seed.db;
    });

    test('its related rows', () async {
      // Arrange
      final stream = db.books.all.stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => db.authors.update(seed.hugo.copyWith(name: 'V. Hugo')),
      );

      // Assert
      expect(reads, 1);
    });

    test('the related rows of its related rows', () async {
      // Arrange
      final stream = db.books.all.stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => db.countries.update(seed.france.copyWith(name: 'République')),
      );

      // Assert
      expect(reads, 1);
    });

    test('the items of its lists', () async {
      // Arrange
      final stream = db.books.all.stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => db.tags.update(seed.poetry.copyWith(label: 'poems')),
      );

      // Assert
      expect(reads, 1);
    });

    test('the links of its lists, with the new rows in the list', () async {
      // Arrange
      final tags = <List<String>>[];
      final subscription = db.books
          .where((o) => o.id.eq(seed.indiana.id))
          .stream()
          .listen((rows) => tags.add([for (final tag in rows.single.tags) tag.label]));
      await pumpEventQueue();

      // Act
      db.books.update(seed.indiana.copyWith(tags: [seed.novel]));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(tags, [
        <String>[],
        ['novel'],
      ]);
    });

    test('an item of a list deleted with its links by a cascade', () async {
      // Arrange
      final stream = db.books.all.stream();

      // Act
      final reads = await readsAfter(stream: stream, write: () => db.tags.key(seed.classic.id).delete());

      // Assert
      expect(reads, 1);
    });

    test('not a table it does not read', () async {
      // Arrange
      final stream = db.books.all.stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => db.loans.insert(LoanDraft(isbn: '111', at: DateTime.utc(2026))),
      );

      // Assert
      expect(reads, 0);
    });

    test('not the tables of another module', () async {
      // Arrange
      final notes = await initializeNotes(leases: leases);
      final stream = db.books.all.stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => notes.notes.insert(const NoteDraft(text: 'other module')),
      );

      // Assert
      expect(reads, 0);
    });

    test('in a join, the tables of both sides', () async {
      // Arrange
      final stream = db.books
          .join(other: db.loans, on: (first, second) => first.isbn.eqColumn(second.isbn))
          .stream(isDistinct: false);

      // Act
      final loan = await readsAfter(
        stream: stream,
        write: () => db.loans.insert(LoanDraft(isbn: '111', at: DateTime.utc(2026))),
      );
      final author = await readsAfter(
        stream: stream,
        write: () => db.authors.update(seed.sand.copyWith(name: 'Aurore')),
      );
      final country = await readsAfter(
        stream: stream,
        write: () => db.countries.insert(const Country(id: 'it', name: 'It')),
      );

      // Assert
      expect([loan, author, country], [1, 1, 1]);
    });

    test('in a left join, the rows that start to match', () async {
      // Arrange
      final counts = <int>[];
      final subscription = db.books
          .leftJoin(other: db.loans, on: (first, second) => first.isbn.eqColumn(second.isbn))
          .where((first, second) => first.id.eq(seed.indiana.id))
          .stream()
          .listen((rows) => counts.add(rows.where((row) => row.second != null).length));
      await pumpEventQueue();

      // Act
      db.books.update(seed.indiana.copyWith(isbn: () => '999'));
      db.loans.insert(LoanDraft(isbn: '999', at: DateTime.utc(2026)));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(counts, [0, 1]);
    });
  });

  group('a query of the catalog follows', () {
    late CatalogTables db;
    late Writer hugo;

    setUp(() async {
      db = await initializeCatalog(leases);
      hugo = writerOf(db: db, name: 'Hugo');
    });

    test('in a reverse relation, the rows of both sides', () async {
      // Arrange
      final stream = db.writers.all.including((o) => o.novels).stream();

      // Act
      final novel = await readsAfter(
        stream: stream,
        write: () => novelOf(db: db, writer: hugo, title: 'a'),
      );
      final writer = await readsAfter(
        stream: stream,
        write: () => writerOf(db: db, name: 'Sand'),
      );
      final label = await readsAfter(stream: stream, write: () => db.labels.insert(const LabelDraft('x')));

      // Assert
      expect([novel, writer, label], [1, 1, 0]);
    });

    test('through a link model, the links and the rows they reach', () async {
      // Arrange
      final novel = novelOf(db: db, writer: hugo, title: 'a');
      final label = db.labels.insert(const LabelDraft('x')).orThrow();
      final stream = db.novels.labelsOf(novel).stream();

      // Act
      final link = await readsAfter(
        stream: stream,
        write: () => db.novelLabels.insert(NovelLabel(novel: novel, label: label, addedAt: DateTime.utc(2026))),
      );
      final renamed = await readsAfter(
        stream: stream,
        write: () => db.labels.update(label.copyWith(name: 'y')),
      );
      final visit = await readsAfter(stream: stream, write: () => db.visits.insert(const VisitDraft('home')));

      // Assert
      expect([link, renamed, visit], [1, 1, 0]);
    });

    test('in a view, the tables its query names and no other', () async {
      // Arrange
      final stream = db.writerCounts.all.stream();

      // Act
      final novel = await readsAfter(
        stream: stream,
        write: () => novelOf(db: db, writer: hugo, title: 'a'),
      );
      final writer = await readsAfter(
        stream: stream,
        write: () => db.writers.update(hugo.copyWith(name: 'Victor')),
      );

      // Assert
      expect([novel, writer], [1, 0]);
    });

    test('in a search, the related rows too', () async {
      // Arrange
      novelOf(db: db, writer: hugo, title: 'Paris');
      final stream = db.novels.search('paris').stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => db.writers.update(hugo.copyWith(name: 'Victor')),
      );

      // Assert
      expect(reads, 1);
    });

    test('in groups, the table of their key', () async {
      // Arrange
      novelOf(db: db, writer: hugo, title: 'a');
      final names = <List<String>>[];
      final subscription = db.novels
          .groupBy((o) => o.writer.name)
          .count()
          .stream()
          .listen((groups) => names.add([for (final g in groups) g.key]));
      await pumpEventQueue();

      // Act
      db.writers.update(hugo.copyWith(name: 'Victor'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(names, [
        ['Hugo'],
        ['Victor'],
      ]);
    });

    test('in a projection, every table of the query', () async {
      // Arrange
      final stream = db.novels.all.select((o) => o.title).stream(isDistinct: false);

      // Act
      final novel = await readsAfter(
        stream: stream,
        write: () => novelOf(db: db, writer: hugo, title: 'a'),
      );
      final writer = await readsAfter(stream: stream, write: () => db.writers.update(hugo.copyWith(stars: 3)));

      // Assert
      expect([novel, writer], [1, 1]);
    });

    test('in a statement in SQL, the tables it names', () async {
      // Arrange
      final stream = db.catalogQueries.lines(writer: hugo.id, pages: 0);

      // Act
      final novel = await readsAfter(
        stream: stream,
        write: () => novelOf(db: db, writer: hugo, title: 'a'),
      );
      final writer = await readsAfter(
        stream: stream,
        write: () => writerOf(db: db, name: 'Sand'),
      );

      // Assert
      expect([novel, writer], [1, 0]);
    });

    test('in a soft-deleted table, a soft delete and a restore', () async {
      // Arrange
      final memo = db.memos.insert(const MemoDraft('m')).orThrow();
      final sizes = <int>[];
      final subscription = db.memos.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      db.memos.key(memo.id).delete();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [1, 0]);
    });

    test('an import of a backup', () async {
      // Arrange
      final backup = db.exportJson();
      novelOf(db: db, writer: hugo, title: 'a');
      final stream = db.novels.all.stream();

      // Act
      final reads = await readsAfter(stream: stream, write: () => db.importJson(backup));

      // Assert
      expect(reads, 1);
      expect(db.novels.all.count(), 0);
    });
  });

  group('what a query does not see', () {
    late NotesTables notes;

    setUp(() async {
      notes = await initializeNotes(leases: leases);
    });

    test('a write to a table it reads by a plain key, other than a delete '
        'that cascades', () async {
      // Arrange
      final folder = notes.folders.insert(const FolderDraft('home')).orThrow();
      notes.notes.insert(NoteDraft(text: 'in home', folderId: folder.id));
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      notes.folders.insert(const FolderDraft('work'));
      notes.folders.update(folder.copyWith(name: 'house'));
      await pumpEventQueue();
      notes.folders.key(folder.id).delete();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [1, 0]);
      expect(notes.notes.all.count(), 0);
    });

    test('a write that matches no row', () async {
      // Arrange
      final stream = notes.notes.all.stream();

      // Act
      final reads = await readsAfter(
        stream: stream,
        write: () => notes.notes.where((o) => o.text.eq('none')).update((u) => u.text('x')),
      );

      // Assert
      expect(reads, 0);
    });

    test('an update that writes the values the row already holds emits '
        'nothing, unless the stream asks for every read', () async {
      // Arrange
      final note = notes.notes.insert(const NoteDraft(text: 'same')).orThrow();

      // Act
      final distinct = await readsAfter(stream: notes.notes.all.stream(), write: () => notes.notes.update(note));
      final every = await readsAfter(
        stream: notes.notes.all.stream(isDistinct: false),
        write: () => notes.notes.update(note),
      );

      // Assert
      expect(distinct, 0);
      expect(every, 1);
    });

    test('a rejected insert', () async {
      // Arrange
      notes.folders.insert(const FolderDraft('home'));
      final stream = notes.folders.all.stream();

      // Act
      final reads = await readsAfter(stream: stream, write: () => notes.folders.insert(const FolderDraft('home')));

      // Assert
      expect(reads, 0);
    });
  });
}
