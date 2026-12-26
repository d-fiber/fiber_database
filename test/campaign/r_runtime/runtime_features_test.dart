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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_seed.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress_bed.dart';
import '../d_builder/tables/trash/database.tables.g.dart';
import '../d_builder/tables/trash/models.dart';

void main() {
  group('an injected clock', () {
    late TrashTables db;
    late DateTime now;

    setUp(() async {
      now = DateTime.utc(2026, 3, 1, 9);
      db = TrashTables();
      await db.initialize(isInMemory: true, clock: () => now);
    });

    tearDown(() => db.dispose());

    Note noteOf(String code) {
      final folder = db.folders.insert(const FolderDraft('work')).orThrow();
      return db.notes.insert(NoteDraft(text: 'a', code: code, folder: folder)).orThrow();
    }

    test('gives @CreatedAt and @UpdatedAt their time', () {
      // Arrange
      final note = noteOf('a');
      now = now.add(const Duration(hours: 2));

      // Act
      db.notes.update(note.copyWith(text: 'b')).orThrow();
      final read = db.notes.key(note.id).get()!;

      // Assert
      expect(note.createdAt, DateTime.utc(2026, 3, 1, 9));
      expect(read.createdAt, DateTime.utc(2026, 3, 1, 9));
      expect(read.updatedAt, DateTime.utc(2026, 3, 1, 11));
    });

    test('gives key().update its @UpdatedAt', () {
      // Arrange
      final note = noteOf('a');
      now = now.add(const Duration(days: 3));

      // Act
      db.notes.key(note.id).update((o) => o.text('b')).orThrow();

      // Assert
      expect(db.notes.key(note.id).get()!.updatedAt, DateTime.utc(2026, 3, 4, 9));
    });

    test('decides which rows expired, for the reads and the purge', () {
      // Arrange
      final visit = db.visits.insert(const VisitDraft('home')).orThrow();
      final early = db.visits.key(visit.id).get();
      now = now.add(const Duration(days: 2));

      // Act
      final late = db.visits.key(visit.id).get();
      final purged = db.visits.expired.purge();

      // Assert
      expect(early, isNotNull);
      expect(late, isNull);
      expect(purged, 1);
    });

    test('dates the trash', () {
      // Arrange
      final note = noteOf('a');

      // Act
      db.notes.key(note.id).delete().orThrow();

      // Assert
      final stamp = db.database.select('SELECT deleted_at FROM trash_notes').single[0] as int;
      expect(stamp, now.microsecondsSinceEpoch);
    });

    test('defaults to the clock of the system', () async {
      // Arrange
      final system = TrashTables();
      await system.initialize(isInMemory: true);
      addTearDown(system.dispose);
      final before = DateTime.now();

      // Act
      final folder = system.folders.insert(const FolderDraft('w')).orThrow();
      final note = system.notes.insert(NoteDraft(text: 'a', code: 'a', folder: folder)).orThrow();

      // Assert
      expect(note.createdAt.isBefore(before.subtract(const Duration(seconds: 1))), isFalse);
      expect(system.lease.clock, same(systemClock));
    });
  });

  group('a rejected write', () {
    late LeaseTracker leases;
    late LibrarySeed seed;

    setUp(() async {
      leases = LeaseTracker();
      seed = await LibrarySeed.seed(leases);
    });

    tearDown(() => leases.release());

    test('names the @Unique field a value is already taken in', () {
      // Act
      final result = seed.db.books.insert(BookDraft(title: 'Copy', author: seed.hugo, isbn: '111'));

      // Assert
      expect(result, isA<Rejected<Book>>());
      final rejected = result as Rejected<Book>;
      expect(rejected.conflict, WriteConflict.unique);
      expect(rejected.fields, [const FieldName('isbn')]);
      expect(rejected.toString(), contains('isbn'));
      expect(
        rejected.orThrow,
        throwsA(isA<DatabaseWriteRejectedError>().having((error) => error.fields, 'fields', [const FieldName('isbn')])),
      );
    });

    test('of a model whose row is gone is missing, and changes nothing', () {
      // Arrange
      final gone = seed.db.authors.insert(AuthorDraft(name: 'Gone', address: LibrarySeed.addressIn('X'))).orThrow();
      seed.db.authors.key(gone.id).purge().orThrow();

      // Act
      final result = seed.db.authors.update(gone.copyWith(name: 'Back'));

      // Assert
      expect(result, isA<Rejected<int>>());
      final rejected = result as Rejected<int>;
      expect(rejected.conflict, WriteConflict.missing);
      expect(rejected.fields, isEmpty);
      expect(seed.db.authors.key(gone.id).get(), isNull);
    });

    test('names the field of a broken rule', () {
      // Arrange
      const rejected = Rejected<int>(
        table: 't',
        conflict: WriteConflict.invalid,
        violation: Violation(field: FieldName('title'), rule: TextLength(min: 1)),
      );

      // Act
      final fields = rejected.fields;

      // Assert
      expect(fields, [const FieldName('title')]);
      expect(rejected.map((value) => '$value').fields, fields);
    });
  });

  group('a page request', () {
    late LeaseTracker leases;
    late StressTables stress;

    setUp(() async {
      leases = LeaseTracker();
      stress = await initializeStress(leases: leases);
      stress.measures.insert(const MeasureDraft()).orThrow();
    });

    tearDown(() => leases.release());

    for (final size in const [0, -1, -50]) {
      test('of $size rows throws an ArgumentError, in release as in debug', () {
        // Act
        TablePage<Measure> read() => stress.measures.page(TablePageRequest(size: size));

        // Assert
        expect(read, throwsArgumentError);
      });
    }

    test('of one row still pages', () {
      // Act
      final page = stress.measures.page(const TablePageRequest(size: 1));

      // Assert
      expect(page.items, hasLength(1));
    });
  });

  group('@Matches', () {
    test('counts characters as a person does', () {
      // Arrange
      const two = Matches('.{2}');

      // Act
      final isEmojiAccepted = two.accepts('😀');
      final isPairAccepted = two.accepts('😀👍');
      final isAccentAccepted = two.accepts('éè');

      // Assert
      expect(isEmojiAccepted, isFalse);
      expect(isPairAccepted, isTrue);
      expect(isAccentAccepted, isTrue);
    });

    test('knows the letters of every alphabet', () {
      // Arrange
      const letters = Matches(r'\p{L}{1,20}');

      // Act
      final names = ['Zoë', 'Łukasz', '美咲', 'Ελένη'].map(letters.accepts);
      final isDigitAccepted = letters.accepts('R2D2');

      // Assert
      expect(names, everyElement(isTrue));
      expect(isDigitAccepted, isFalse);
    });
  });

  group('a distinct stream', () {
    late LeaseTracker leases;
    late StressTables stress;

    setUp(() async {
      leases = LeaseTracker();
      stress = await initializeStress(leases: leases);
    });

    tearDown(() => leases.release());

    Future<List<List<Measure>>> seenAfter({
      required Stream<List<Measure>> stream,
      required void Function() write,
    }) async {
      final seen = <List<Measure>>[];
      final subscription = stream.listen(seen.add);
      await pumpEventQueue();
      write();
      await pumpEventQueue();
      await subscription.cancel();
      return seen;
    }

    test('compares the stored bytes, not the identity of the lists', () async {
      // Arrange
      final row = stress.measures.insert(MeasureDraft(data: Uint8List.fromList([1, 2, 3]))).orThrow();

      // Act
      final same = await seenAfter(
        stream: stress.measures.all.stream(),
        write: () => stress.measures.update(row).orThrow(),
      );
      final changed = await seenAfter(
        stream: stress.measures.all.stream(),
        write: () => stress.measures.update(row.copyWith(data: () => Uint8List.fromList([1, 2, 4]))).orThrow(),
      );

      // Assert
      expect(same, hasLength(1));
      expect(changed, hasLength(2));
      expect(changed.last.single.data, [1, 2, 4]);
    });

    test('emits a change of a related row, read in the same query', () async {
      // Arrange
      final seed = await LibrarySeed.seed(leases);

      // Act
      final seen = <List<Book>>[];
      final subscription = seed.db.books.all.stream().listen(seen.add);
      await pumpEventQueue();
      seed.db.authors.update(seed.hugo.copyWith(name: 'V. Hugo')).orThrow();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, hasLength(2));
      expect(
        seen.last.where((book) => book.author.id == seed.hugo.id).first.author,
        isA<Author>().having((author) => author.name, 'name', 'V. Hugo'),
      );
    });

    test('emits once a row comes back after a write that undid it', () async {
      // Arrange
      final row = stress.measures.insert(const MeasureDraft(count: 1)).orThrow();
      final seen = <int?>[];
      final subscription = stress.measures.all.stream().listen((rows) => seen.add(rows.single.count));
      await pumpEventQueue();

      // Act
      stress.measures.update(row.copyWith(count: () => 2)).orThrow();
      await pumpEventQueue();
      stress.measures.update(row.copyWith(count: () => 2)).orThrow();
      await pumpEventQueue();
      stress.measures.update(row).orThrow();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, [1, 2, 1]);
    });
  });

  group('the rows of one read', () {
    late LeaseTracker leases;
    late LibrarySeed seed;

    setUp(() async {
      leases = LeaseTracker();
      seed = await LibrarySeed.seed(leases);
    });

    tearDown(() => leases.release());

    test('share the model of a related row met several times', () {
      // Act
      final books = seed.db.books.where((o) => o.author.id.eq(seed.hugo.id)).get();

      // Assert
      expect(books.length, greaterThan(1));
      final authors = books.map((book) => book.author).toList();
      expect(authors.every((author) => identical(author, authors.first)), isTrue);
    });

    test('of two reads are not shared', () {
      // Act
      final first = seed.db.books.key(seed.miserables.id).get()!;
      final second = seed.db.books.key(seed.miserables.id).get()!;

      // Assert
      expect(identical(first.author, second.author), isFalse);
      expect(first.author.name, second.author.name);
    });
  });
}
