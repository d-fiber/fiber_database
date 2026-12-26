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

import '../d_builder/tables/trash/database.tables.g.dart';
import '../d_builder/tables/trash/models.dart';

void main() {
  late TrashTables db;
  late DateTime now;

  setUp(() async {
    now = DateTime.utc(2026, 3, 1, 9);
    db = TrashTables();
    await db.initialize(isInMemory: true, clock: () => now);
  });

  tearDown(() => db.dispose());

  Folder folderOf(String name) => db.folders.insert(FolderDraft(name)).orThrow();

  Note noteOf({required Folder folder, required String code}) =>
      db.notes.insert(NoteDraft(text: 'note $code', code: code, folder: folder)).orThrow();

  Attachment attachmentOf(Note note) => db.attachments.insert(AttachmentDraft(name: 'file', note: note)).orThrow();

  int stampOf({required String table, required int id}) =>
      db.database.select('SELECT deleted_at FROM $table WHERE id = ?', [id]).single['deleted_at'] as int;

  group('a soft delete of a parent', () {
    test('trashes the rows of the tables with soft delete that cascade from '
        'it, all the way down, with one shared trash time', () {
      // Arrange
      final work = folderOf('work');
      final note = noteOf(folder: work, code: 'a');
      final file = attachmentOf(note);

      // Act
      db.folders.key(work.id).delete().orThrow();

      // Assert
      expect(db.notes.all.count(), 0);
      expect(db.attachments.all.count(), 0);
      expect(db.notes.trashed.count(), 1);
      expect(db.attachments.trashed.count(), 1);
      final stamp = stampOf(table: 'trash_folders', id: work.id);
      expect(stampOf(table: 'trash_notes', id: note.id), stamp);
      expect(stampOf(table: 'trash_attachments', id: file.id), stamp);
    });

    test('leaves alone a table without soft delete, and a relation that sets '
        'null on delete', () {
      // Arrange
      final work = folderOf('work');
      final note = noteOf(folder: work, code: 'a');
      final pin = db.pins.insert(PinDraft(note)).orThrow();
      final draft = db.drafts.insert(DraftDraft(work)).orThrow();

      // Act
      db.folders.key(work.id).delete().orThrow();

      // Assert
      expect(db.pins.key(pin.id).get(), isNotNull);
      expect(db.drafts.key(draft.id).get(), isNotNull);
      expect(db.drafts.trashed.count(), 0);
    });

    test('does not touch the children of another parent', () {
      // Arrange
      final work = folderOf('work');
      final home = folderOf('home');
      noteOf(folder: work, code: 'a');
      final kept = noteOf(folder: home, code: 'b');

      // Act
      db.folders.key(work.id).delete().orThrow();

      // Assert
      expect(db.notes.all.get().map((note) => note.id), [kept.id]);
    });

    test('through a query trashes the children of every row it trashes', () {
      // Arrange
      final work = folderOf('work');
      final home = folderOf('home');
      noteOf(folder: work, code: 'a');
      noteOf(folder: home, code: 'b');

      // Act
      final count = db.folders.where((o) => o.id.isIn([work.id, home.id])).delete().orThrow();

      // Assert
      expect(count, 2);
      expect(db.notes.all.count(), 0);
      expect(db.notes.trashed.count(), 2);
    });

    test('is seen by the streams of the children tables', () async {
      // Arrange
      final work = folderOf('work');
      noteOf(folder: work, code: 'a');
      final counts = <int>[];
      final subscription = db.notes.all.stream().listen((notes) => counts.add(notes.length));
      await pumpEventQueue();

      // Act
      db.folders.key(work.id).delete().orThrow();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(counts, [1, 0]);
    });

    test('rolls back with the parent when the transaction around it throws', () {
      // Arrange
      final work = folderOf('work');
      noteOf(folder: work, code: 'a');

      // Act
      expect(
        () => db.transaction(() {
          db.folders.key(work.id).delete().orThrow();
          throw StateError('undo');
        }),
        throwsStateError,
      );

      // Assert
      expect(db.notes.all.count(), 1);
      expect(db.folders.all.count(), 1);
    });
  });

  group('a restore of a parent', () {
    test('brings back the children trashed with it, all the way down', () {
      // Arrange
      final work = folderOf('work');
      final note = noteOf(folder: work, code: 'a');
      attachmentOf(note);
      db.folders.key(work.id).delete().orThrow();

      // Act
      final restored = db.folders.key(work.id).restore().orThrow();

      // Assert
      expect(restored, 1);
      expect(db.notes.all.count(), 1);
      expect(db.attachments.all.count(), 1);
      expect(db.notes.trashed.count(), 0);
    });

    test('leaves in the trash a child the user trashed on its own before', () {
      // Arrange
      final work = folderOf('work');
      final before = noteOf(folder: work, code: 'a');
      final along = noteOf(folder: work, code: 'b');
      db.notes.key(before.id).delete().orThrow();
      now = now.add(const Duration(minutes: 1));
      db.folders.key(work.id).delete().orThrow();

      // Act
      db.folders.key(work.id).restore().orThrow();

      // Assert
      expect(db.notes.all.get().map((note) => note.id), [along.id]);
      expect(db.notes.trashed.get().map((note) => note.id), [before.id]);
    });

    test('of one parent trashed with others brings back its children only', () {
      // Arrange
      final work = folderOf('work');
      final home = folderOf('home');
      final a = noteOf(folder: work, code: 'a');
      noteOf(folder: home, code: 'b');
      db.folders.where((o) => o.id.isIn([work.id, home.id])).delete().orThrow();

      // Act
      db.folders.key(work.id).restore().orThrow();

      // Assert
      expect(db.notes.all.get().map((note) => note.id), [a.id]);
      expect(db.notes.trashed.count(), 1);
    });

    test('tells apart two operations made at the same instant of the clock', () {
      // Arrange
      final work = folderOf('work');
      final first = noteOf(folder: work, code: 'a');
      final second = noteOf(folder: work, code: 'b');
      db.notes.key(first.id).delete().orThrow();
      db.folders.key(work.id).delete().orThrow();
      final firstStamp = stampOf(table: 'trash_notes', id: first.id);
      final folderStamp = stampOf(table: 'trash_folders', id: work.id);

      // Act
      db.folders.key(work.id).restore().orThrow();

      // Assert
      expect(firstStamp, isNot(folderStamp));
      expect(db.notes.all.get().map((note) => note.id), [second.id]);
    });

    test('is rejected as unique when a live row took a unique value of a '
        'child, and nothing comes back', () {
      // Arrange
      final work = folderOf('work');
      final home = folderOf('home');
      noteOf(folder: work, code: 'a');
      db.folders.key(work.id).delete().orThrow();
      noteOf(folder: home, code: 'a');

      // Act
      final result = db.folders.key(work.id).restore();

      // Assert
      expect(result, isA<Rejected<int>>());
      final rejected = result as Rejected<int>;
      expect(rejected.conflict, WriteConflict.unique);
      expect(db.folders.trashed.count(), 1);
      expect(db.notes.trashed.count(), 1);
    });
  });

  test('a purge of a parent deletes its children for good, and the streams '
      'of their tables see it', () async {
    // Arrange
    final work = folderOf('work');
    final note = noteOf(folder: work, code: 'a');
    db.pins.insert(PinDraft(note)).orThrow();
    final pins = <int>[];
    final subscription = db.pins.all.stream().listen((rows) => pins.add(rows.length));
    await pumpEventQueue();

    // Act
    db.folders.key(work.id).purge().orThrow();
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(db.notes.trashed.count(), 0);
    expect(pins, [1, 0]);
  });
}
