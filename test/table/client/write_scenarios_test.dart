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
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/folder.dart';
import '../../support/tables/notes/note.dart';
import '../../support/tables/notes/sample.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/values/note_id.dart';
import '../../support/tables/values/priority.dart';
import '../../support/tables/values/title.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  test('insert answers the row with the key SQLite gave it', () {
    // Arrange
    const draft = NoteDraft(text: 'first');

    // Act
    final first = notes.notes.insert(draft).orThrow();
    final second = notes.notes.insert(draft).orThrow();

    // Assert
    expect(first.id, const NoteId(1));
    expect(second.id, const NoteId(2));
    expect(first.priority, Priority.normal);
    expect(notes.notes.key(first.id).get()?.text, 'first');
  });

  test('a deleted key is never given again', () {
    // Arrange
    final first = notes.notes.insert(const NoteDraft(text: 'a')).orThrow();
    notes.notes.key(first.id).delete();

    // Act
    final next = notes.notes.insert(const NoteDraft(text: 'b')).orThrow();

    // Assert
    expect(next.id, const NoteId(2));
  });

  test('all.insert answers the rows in order', () {
    // Arrange
    const drafts = [NoteDraft(text: 'a'), NoteDraft(text: 'b')];

    // Act
    final rows = notes.notes.all.insert(drafts).orThrow();

    // Assert
    expect(rows.map((row) => row.text).toList(), ['a', 'b']);
    expect(notes.notes.all.count(), 2);
    expect(notes.notes.all.insert(const []).orThrow(), isEmpty);
  });

  test('update by key writes the row and counts it', () {
    // Arrange
    final note = notes.notes.insert(const NoteDraft(text: 'a')).orThrow();
    final changed = Note(id: note.id, text: 'b', priority: Priority.high);

    // Act
    final updated = notes.notes.update(changed).orThrow();
    final missing = notes.notes.update(const Note(id: NoteId(404), text: 'x'));

    // Assert
    expect(updated, 1);
    expect(missing, isA<Rejected<int>>());
    expect((missing as Rejected<int>).conflict, WriteConflict.missing);
    expect(notes.notes.key(note.id).get()?.priority, Priority.high);
  });

  test('save inserts, then replaces the row with the same key', () {
    // Arrange
    const note = Note(id: NoteId(7), text: 'a');

    // Act
    final inserted = notes.notes.save(note).orThrow();
    final replaced = notes.notes.save(const Note(id: NoteId(7), text: 'b')).orThrow();
    final all = notes.notes.all.save(const [Note(id: NoteId(7), text: 'c'), Note(id: NoteId(8), text: 'd')]).orThrow();

    // Assert
    expect(inserted.text, 'a');
    expect(replaced.text, 'b');
    expect(all.map((row) => row.text).toList(), ['c', 'd']);
    expect(notes.notes.all.count(), 2);
  });

  test('delete, keys().delete and a filtered delete count the rows', () {
    // Arrange
    final rows = notes.notes.all.insert(const [
      NoteDraft(text: 'a'),
      NoteDraft(text: 'b'),
      NoteDraft(text: 'c'),
      NoteDraft(text: 'd', priority: Priority.low),
    ]).orThrow();

    // Act
    final one = notes.notes.key(rows[0].id).delete().orThrow();
    final each = notes.notes.keys([rows[1].id, const NoteId(404)]).delete().orThrow();
    final where = notes.notes.where((o) => o.priority.eq(Priority.low)).delete().orThrow();

    // Assert
    expect([one, each, where], [1, 1, 1]);
    expect(notes.notes.all.get().map((row) => row.text).toList(), ['c']);
  });

  test('a filtered update sets values and adds to nothing else', () {
    // Arrange
    notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b')]);

    // Act
    final count = notes.notes
        .where((o) => o.text.eq('a'))
        .update((o) => o.priority(Priority.high)..pinnedAt(DateTime.utc(2026)))
        .orThrow();

    // Assert
    expect(count, 1);
    expect(notes.notes.where((o) => o.priority.eq(Priority.high)).one()?.pinnedAt, DateTime.utc(2026));
  });

  test('an update of a limited query writes only the rows it reads', () {
    // Arrange
    notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b'), NoteDraft(text: 'c')]);

    // Act
    final count = notes.notes
        .where((o) => o.priority.eq(Priority.normal))
        .order(column: (o) => o.id, isDescending: true)
        .limit(2)
        .update((o) => o.priority(Priority.low))
        .orThrow();

    // Assert
    expect(count, 2);
    expect(notes.notes.where((o) => o.priority.eq(Priority.low)).get().map((row) => row.text).toList(), ['b', 'c']);
  });

  test('an update that sets nothing is refused', () {
    // Arrange
    final query = notes.notes.where((o) => o.text.eq('a'));

    // Act
    void update() => query.update((o) => o);

    // Assert
    expect(update, throwsA(isA<DatabaseEmptyUpdateError>()));
  });

  test('all.delete deletes every row', () {
    // Arrange
    notes.notes.all.insert(const [NoteDraft(text: 'a'), NoteDraft(text: 'b')]);

    // Act
    final count = notes.notes.all.delete().orThrow();

    // Assert
    expect(count, 2);
  });

  test('a value already taken in a unique column is rejected', () {
    // Arrange
    notes.folders.insert(const FolderDraft('home'));

    // Act
    final result = notes.folders.insert(const FolderDraft('home'));

    // Assert
    expect(
      result,
      isA<Rejected<Folder>>()
          .having((rejected) => rejected.conflict, 'conflict', WriteConflict.unique)
          .having((rejected) => rejected.table, 'table', 'notes_folders'),
    );
    expect(result.valueOrNull, isNull);
    expect(result.orThrow, throwsA(isA<DatabaseWriteRejectedError>()));
    expect(notes.folders.all.count(), 1);
  });

  test('a key already taken is rejected on insert', () {
    // Arrange
    final sample = Sample(
      id: 'same',
      integer: 1,
      real: 1,
      flag: true,
      text: 'a',
      moment: DateTime.utc(2026),
      span: Duration.zero,
      bytes: Uint8List(0),
      priority: Priority.low,
      title: const Title('a'),
    );
    notes.samples.insert(sample);

    // Act
    final result = notes.samples.insert(sample);

    // Assert
    expect(
      result,
      isA<Rejected<Sample>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.primaryKey),
    );
  });

  test('a reference to no row is rejected, and deleting cascades', () {
    // Arrange
    final folder = notes.folders.insert(const FolderDraft('home')).orThrow();
    notes.notes.insert(NoteDraft(text: 'in home', folderId: folder.id));

    // Act
    final orphan = notes.notes.insert(const NoteDraft(text: 'x', folderId: 404));
    notes.folders.key(folder.id).delete();

    // Assert
    expect(orphan, isA<Rejected<Note>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.foreignKey));
    expect(notes.notes.all.count(), 0);
  });

  test('all.insert keeps nothing when one row is rejected', () {
    // Arrange
    const drafts = [FolderDraft('a'), FolderDraft('a')];

    // Act
    final result = notes.folders.all.insert(drafts);

    // Assert
    expect(result, isA<Rejected<List<Folder>>>());
    expect(notes.folders.all.count(), 0);
  });

  test('a released lease refuses every query', () {
    // Arrange
    notes.lease.release();

    // Act
    void read() => notes.notes.all.get();

    // Assert
    expect(read, throwsA(isA<NotInitializedError>()));
  });

  test('insert gives back the row as stored for a text with a lone surrogate', () {
    // Arrange
    const draft = NoteDraft(text: 'lone \uD800');

    // Act
    final inserted = notes.notes.insert(draft).orThrow();

    // Assert
    expect(inserted.text, 'lone \uFFFD');
    expect(inserted.text, notes.notes.key(inserted.id).get()?.text);
  });

  test('insert gives back the row as stored for a local DateTime', () {
    // Arrange
    final draft = NoteDraft(text: 'pinned', pinnedAt: DateTime(2024, 3, 31, 2, 30));

    // Act
    final inserted = notes.notes.insert(draft).orThrow();

    // Assert
    expect(inserted.pinnedAt?.isUtc, isTrue);
    expect(inserted.pinnedAt, notes.notes.key(inserted.id).get()?.pinnedAt);
  });
}
