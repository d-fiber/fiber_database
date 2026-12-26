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
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/note.dart';
import '../../support/tables/notes_bed.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;
  late List<List<String>> seen;
  late StreamSubscription<List<Note>> subscription;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
    seen = [];
    subscription = notes.notes
        .order(column: (o) => o.id)
        .stream()
        .listen((rows) => seen.add(rows.map((row) => row.text).toList()));
    await pumpEventQueue();
  });

  tearDown(() async {
    await subscription.cancel();
    leases.release();
  });

  test('a stream gives the rows at once', () {
    // Arrange
    final first = seen;

    // Act
    final rows = first.single;

    // Assert
    expect(rows, isEmpty);
  });

  test('each write gives the rows again', () async {
    // Arrange
    final note = notes.notes.insert(const NoteDraft(text: 'a')).orThrow();

    // Act
    await pumpEventQueue();
    notes.notes.key(note.id).delete();
    await pumpEventQueue();

    // Assert
    expect(seen, [
      <String>[],
      ['a'],
      <String>[],
    ]);
  });

  test('a transaction gives the rows once, after it commits', () async {
    // Arrange
    const drafts = [NoteDraft(text: 'a'), NoteDraft(text: 'b')];

    // Act
    notes.transaction(() => drafts.forEach(notes.notes.insert));
    await pumpEventQueue();

    // Assert
    expect(seen, [
      <String>[],
      ['a', 'b'],
    ]);
  });

  test('a transaction rolled back gives nothing', () async {
    // Arrange
    void run() => notes.transaction(() {
      notes.notes.insert(const NoteDraft(text: 'a'));
      throw const FormatException('stop');
    });

    // Act
    expect(run, throwsFormatException);
    await pumpEventQueue();

    // Assert
    expect(seen, [<String>[]]);
  });

  test('a write that changes no row and another table give nothing', () async {
    // Arrange
    final query = notes.notes.where((o) => o.text.eq('none'));

    // Act
    query.delete();
    notes.folders.insert(const FolderDraft('home'));
    await pumpEventQueue();

    // Assert
    expect(seen, [<String>[]]);
  });

  test('SQL written by hand is not seen', () async {
    // Arrange
    const sql = "INSERT INTO notes_notes (text, priority) VALUES ('raw', 'low')";

    // Act
    notes.database.execute(sql);
    await pumpEventQueue();

    // Assert
    expect(seen, [<String>[]]);
  });

  test('a cancelled stream gives nothing more', () async {
    // Arrange
    await subscription.cancel();

    // Act
    notes.notes.insert(const NoteDraft(text: 'a'));
    await pumpEventQueue();

    // Assert
    expect(seen, [<String>[]]);
  });
}
