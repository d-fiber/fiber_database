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

import 'package:flutter_test/flutter_test.dart';

import '../support/scenario_support.dart';
import '../support/tables/notes/database.tables.g.dart';
import '../support/tables/notes_bed.dart';
import '../support/tables/values/priority.dart';

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    folder = DatabaseFolder();
    notes = await initializeNotes(leases: leases, database: await folder.open());
  });

  tearDown(() {
    leases.release();
    folder.delete();
  });

  List<NoteDraft> drafts(int count) => [
    for (var index = 0; index < count; index++)
      NoteDraft(text: 'note $index', priority: Priority.values[index % Priority.values.length]),
  ];

  Duration time(void Function() work) {
    final stopwatch = Stopwatch()..start();
    work();
    return stopwatch.elapsed;
  }

  test('ten thousand rows written with all.insert take under 3 s', () {
    // Arrange
    final rows = drafts(10000);

    // Act
    final elapsed = time(() => notes.notes.all.insert(rows).orThrow());

    // Assert
    expect(elapsed, lessThan(const Duration(seconds: 3)));
    expect(notes.notes.all.count(), 10000);
  });

  test('ten thousand inserts in one transaction take under 5 s', () {
    // Arrange
    final rows = drafts(10000);

    // Act
    final elapsed = time(() => notes.transaction(() => rows.forEach(notes.notes.insert)));

    // Assert
    expect(elapsed, lessThan(const Duration(seconds: 5)));
    expect(notes.notes.all.count(), 10000);
  });

  test('a query of ten thousand rows takes under 2 s', () {
    // Arrange
    notes.notes.all.insert(drafts(10000));

    // Act
    late int count;
    final elapsed = time(
      () => count = notes.notes
          .where((o) => o.text.startsWith('note'))
          .order(column: (o) => o.id, isDescending: true)
          .get()
          .length,
    );

    // Assert
    expect(elapsed, lessThan(const Duration(seconds: 2)));
    expect(count, 10000);
  });

  test('a thousand finds by key take under 1 s', () {
    // Arrange
    final rows = notes.notes.all.insert(drafts(1000)).orThrow();

    // Act
    final elapsed = time(() {
      for (final row in rows) {
        notes.notes.key(row.id).get();
      }
    });

    // Assert
    expect(elapsed, lessThan(const Duration(seconds: 1)));
  });
}
