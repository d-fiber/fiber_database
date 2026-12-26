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

import 'dart:convert';

import 'package:database_example/gen/database/tables.g.dart';
import 'package:database_example/src/note.dart';
import 'package:database_example/src/priority.dart';
import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/encrypted_notes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late EncryptedNotes file;
  late DatabaseExampleTables database;

  setUp(() async {
    file = EncryptedNotes();
    database = await file.initializeTables();
  });

  tearDown(() async {
    await database.dispose();
    file.delete();
  });

  test('an inserted note reads back, and the file is encrypted', () {
    const draft = NoteDraft(text: 'Buy milk', priority: Priority.high);

    final note = database.notes.insert(draft).orThrow();

    final read = database.notes.key(note.id).get();
    expect(read?.text, 'Buy milk');
    expect(read?.priority, Priority.high);
    expect(read?.pinnedAt, isNull);
    database.database.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    final header = file.file.readAsBytesSync().sublist(0, 15);
    expect(header, isNot(ascii.encode('SQLite format 3')));
  });

  test('a filter keeps the pinned notes that match, newest first', () {
    final pinned = DateTime.utc(2026, 11, 29);
    database.notes.all.insert([
      NoteDraft(text: 'Dart one', pinnedAt: pinned),
      const NoteDraft(text: 'Dart two'),
      NoteDraft(text: 'Flutter', pinnedAt: pinned),
      NoteDraft(text: 'Dart three', pinnedAt: pinned),
    ]);

    final notes = database.notes
        .where((o) => o.pinnedAt.isNotNull()..text.contains('Dart'))
        .order(column: (o) => o.id, isDescending: true)
        .get();

    expect(notes.map((note) => note.text), ['Dart three', 'Dart one']);
  });

  test('a typed update pins a note and a delete removes it', () {
    final note = database.notes.insert(const NoteDraft(text: 'Call Ada')).orThrow();
    final pinned = DateTime.utc(2026, 11, 29);

    database.notes.where((o) => o.id.eq(note.id)).update((o) => o.pinnedAt(pinned));
    final afterUpdate = database.notes.key(note.id).get();
    database.notes.key(note.id).delete();

    expect(afterUpdate?.pinnedAt, pinned);
    expect(database.notes.key(note.id).get(), isNull);
  });

  test('stream gives the rows again after a write', () async {
    final emitted = <List<Note>>[];
    final subscription = database.notes.all.stream().listen(emitted.add);
    await pumpEventQueue();

    database.notes.insert(const NoteDraft(text: 'Water the plants'));
    await pumpEventQueue();

    await subscription.cancel();
    expect(emitted.map((notes) => notes.length), [0, 1]);
  });

  test('a note filed in a folder reads it back, and filters by it', () {
    final ideas = database.folders.insert(const FolderDraft('Ideas')).orThrow();
    database.notes.all.insert([NoteDraft(text: 'Write a song', folder: ideas), const NoteDraft(text: 'Buy milk')]);

    final filed = database.notes.where((o) => o.folder.name.eq('Ideas')).get();

    expect(filed.single.text, 'Write a song');
    expect(filed.single.folder?.name, 'Ideas');
  });

  test('a search finds the notes whatever the case and the accents, and a '
      'text too long is refused', () {
    database.notes.all.insert(const [NoteDraft(text: 'Café au lait'), NoteDraft(text: 'Thé vert')]);

    final found = database.notes.search('CAFE').get();
    final tooLong = database.notes.insert(NoteDraft(text: 'x' * 501));

    expect(found.single.text, 'Café au lait');
    expect(tooLong, isA<Rejected<Note>>());
  });

  test('the tables open in memory for a test, and a folder lists its notes', () async {
    await database.dispose();
    final memory = DatabaseExampleTables();
    await memory.initialize(isInMemory: true);
    addTearDown(memory.dispose);
    final folder = memory.folders.insert(const FolderDraft('Home')).orThrow();

    memory.notes.insert(NoteDraft(text: 'Milk', folder: folder)).orThrow();
    final notes = memory.folders.notesOf(folder).get();

    expect(notes.single.text, 'Milk');
  });
}
