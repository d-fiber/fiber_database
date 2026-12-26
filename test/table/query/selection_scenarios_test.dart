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
import '../../support/tables/catalog/database.tables.g.dart' as catalog_tables;
import '../../support/tables/catalog/novel_label.dart';
import '../../support/tables/catalog_bed.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/values/note_id.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  group('key', () {
    test('reads, counts and finds the row of its key, and nothing for a key no row holds', () {
      // Arrange
      final note = notes.notes.insert(const NoteDraft(text: 'milk')).orThrow();
      final missing = notes.notes.key(const NoteId(404));

      // Act
      final selected = notes.notes.key(note.id);

      // Assert
      expect(selected.key, note.id);
      expect(selected.get()?.text, 'milk');
      expect(selected.require().text, 'milk');
      expect(selected.count(), 1);
      expect(selected.exists(), isTrue);
      expect(missing.get(), isNull);
      expect(missing.count(), 0);
      expect(missing.exists(), isFalse);
    });

    test('require names the table and the key when no row holds it', () {
      // Arrange
      final missing = notes.notes.key(const NoteId(404));

      // Act
      void require() => missing.require();

      // Assert
      expect(
        require,
        throwsA(
          isA<StateError>().having((error) => error.message, 'message', 'No live row of notes_notes has the key 404.'),
        ),
      );
    });

    test('stream gives the row now, then after each write that changes it, then null once deleted', () async {
      // Arrange
      final note = notes.notes.insert(const NoteDraft(text: 'milk')).orThrow();
      final seen = <String?>[];
      final subscription = notes.notes.key(note.id).stream().listen((row) => seen.add(row?.text));
      await pumpEventQueue();

      // Act
      notes.notes.key(note.id).update((o) => o.text('oat milk'));
      await pumpEventQueue();
      notes.notes.insert(const NoteDraft(text: 'other'));
      await pumpEventQueue();
      notes.notes.key(note.id).delete();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, ['milk', 'oat milk', null]);
    });

    test('update of a key no row holds changes nothing and is not rejected', () {
      // Arrange
      final missing = notes.notes.key(const NoteId(404));

      // Act
      final result = missing.update((o) => o.text('gone'));

      // Assert
      expect(result.orThrow(), 0);
    });
  });

  group('keys', () {
    test('selects the rows of the keys given, and none for an empty list', () {
      // Arrange
      final rows = notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b'), NoteDraft(text: 'c')]);
      final [first, _, third] = rows.orThrow();

      // Act
      final selected = notes.notes.keys([first.id, third.id]);
      final none = notes.notes.keys(const []);

      // Assert
      expect(selected.get().map((note) => note.text), ['a', 'c']);
      expect(selected.count(), 2);
      expect(none.get(), isEmpty);
      expect(none.delete().orThrow(), 0);
      expect(notes.notes.all.count(), 3);
    });

    test('of a key of two columns, and of none, delete what they select', () async {
      // Arrange
      final catalog = await initializeCatalog(leases);
      final writer = writerOf(db: catalog, name: 'Hugo');
      final novel = novelOf(db: catalog, writer: writer, title: 'Les Misérables');
      final label = catalog.labels.insert(const catalog_tables.LabelDraft('picked')).orThrow();
      catalog.novelLabels.insert(NovelLabel(novel: novel, label: label, addedAt: DateTime.utc(2026))).orThrow();
      final key = catalog_tables.NovelLabelKey(novel: novel.id, label: label.id);

      // Act
      final none = catalog.novelLabels.keys(const []).delete().orThrow();
      final deleted = catalog.novelLabels.keys([key]).delete().orThrow();

      // Assert
      expect(none, 0);
      expect(deleted, 1);
      expect(catalog.novelLabels.all.count(), 0);
    });
  });

  group('all', () {
    test('saves several rows in place of those of the same key, and deletes every row', () {
      // Arrange
      final [first, second] = notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b')]).orThrow();

      // Act
      final saved = notes.notes.all.save([first.copyWith(text: 'A'), second]).orThrow();
      final texts = notes.notes.order(column: (o) => o.id).select((o) => o.text).get();
      final deleted = notes.notes.all.delete().orThrow();

      // Assert
      expect(saved.map((note) => note.text), ['A', 'b']);
      expect(texts, ['A', 'b']);
      expect(deleted, 2);
      expect(notes.notes.all.exists(), isFalse);
    });

    test('an ordered query updates and deletes the rows it reads', () {
      // Arrange
      notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b'), NoteDraft(text: 'c')]);
      final firstTwo = notes.notes.order(column: (o) => o.text).limit(2);

      // Act
      final updated = firstTwo.update((o) => o.text('x')).orThrow();
      final deleted = notes.notes.order(column: (o) => o.text).limit(1).delete().orThrow();

      // Assert
      expect(updated, 2);
      expect(deleted, 1);
      expect(notes.notes.all.get().map((note) => note.text), ['x', 'x']);
    });
  });

  group('ListSelection.of and KeySelection.of', () {
    test('read as the query reads', () async {
      // Arrange
      final note = notes.notes.insert(const NoteDraft(text: 'milk')).orThrow();
      final every = ListSelection.of(notes.notes.order(column: (o) => o.text));
      final one = KeySelection.of(notes.notes.key(note.id));

      // Act
      final rows = await every.stream().first;
      final row = await one.stream().first;

      // Assert
      expect(every.get().single.text, 'milk');
      expect(every.count(), 1);
      expect(every.exists(), isTrue);
      expect(rows.single.text, 'milk');
      expect(one.get()?.text, 'milk');
      expect(one.require().text, 'milk');
      expect(one.count(), 1);
      expect(one.exists(), isTrue);
      expect(row?.text, 'milk');
    });

    test('delete what they select', () {
      // Arrange
      final [first, second] = notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b')]).orThrow();
      final one = KeySelection.of(notes.notes.key(first.id));
      final rest = ListSelection.of(notes.notes.keys([second.id]));

      // Act
      one.delete();
      rest.delete();

      // Assert
      expect(notes.notes.all.count(), 0);
    });

    test('throw when the table refuses the delete', () {
      // Arrange
      final label = notes.labels.insert(const LabelDraft('home')).orThrow();
      notes.notes.insert(NoteDraft(text: 'milk', label: label)).orThrow();
      final one = KeySelection.of(notes.labels.key(label.id));
      final every = ListSelection.of(notes.labels.all);

      // Act
      void deleteOne() => one.delete();
      void deleteEvery() => every.delete();

      // Assert
      expect(deleteOne, throwsA(isA<DatabaseWriteRejectedError>()));
      expect(deleteEvery, throwsA(isA<DatabaseWriteRejectedError>()));
      expect(notes.labels.all.count(), 1);
    });
  });

  group('unique', () {
    test('names the columns it picks when no unique index covers them', () {
      // Arrange
      final byText = notes.notes.unique((o) => [o.text]);

      // Act
      void save() => byText.save(const NoteDraft(text: 'milk'));

      // Assert
      expect(
        save,
        throwsA(
          isA<DatabaseNotUniqueError>().having(
            (error) => error.message,
            'message',
            startsWith('unique on notes_notes picks text,'),
          ),
        ),
      );
    });
  });

  test('expired purges nothing on a table whose rows never expire', () {
    // Arrange
    notes.notes.insert(const NoteDraft(text: 'milk'));

    // Act
    final purged = notes.notes.expired.purge();

    // Assert
    expect(purged, 0);
    expect(notes.notes.all.count(), 1);
  });
}
