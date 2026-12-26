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
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes_bed.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  test('a transaction keeps every write and answers its value', () {
    // Arrange
    const drafts = [NoteDraft(text: 'a'), NoteDraft(text: 'b')];

    // Act
    final count = notes.transaction(() {
      drafts.forEach(notes.notes.insert);
      return notes.notes.all.count();
    });

    // Assert
    expect(count, 2);
    expect(notes.notes.all.count(), 2);
    expect(notes.database.autocommit, isTrue);
  });

  test('a transaction that throws keeps nothing and throws again', () {
    // Arrange
    notes.notes.insert(const NoteDraft(text: 'before'));

    // Act
    void run() => notes.transaction(() {
      notes.notes.insert(const NoteDraft(text: 'inside'));
      throw const FormatException('stop');
    });

    // Assert
    expect(run, throwsFormatException);
    expect(notes.notes.all.count(), 1);
    expect(notes.database.autocommit, isTrue);
  });

  test('an inner transaction that throws undoes only its own writes', () {
    // Arrange
    const outer = NoteDraft(text: 'outer');

    // Act
    notes.transaction(() {
      notes.notes.insert(outer);
      try {
        notes.transaction(() {
          notes.notes.insert(const NoteDraft(text: 'inner'));
          throw const FormatException('stop');
        });
      } on FormatException {
        notes.notes.insert(const NoteDraft(text: 'after'));
      }
    });

    // Assert
    expect([for (final row in notes.notes.all.get()) row.text], ['outer', 'after']);
  });

  test('a rejected write in a transaction can be handled inside it', () {
    // Arrange
    notes.folders.insert(const FolderDraft('home'));

    // Act
    final rejected = notes.transaction(() {
      notes.notes.insert(const NoteDraft(text: 'kept'));
      return notes.folders.insert(const FolderDraft('home'));
    });

    // Assert
    expect(rejected.isWritten, isFalse);
    expect(notes.notes.all.count(), 1);
  });

  test('an action that answers a future keeps nothing and is refused', () {
    // Arrange
    Future<void> action() async {
      notes.notes.insert(const NoteDraft(text: 'async'));
    }

    // Act
    void run() => notes.transaction(action);

    // Assert
    expect(run, throwsA(isA<DatabaseAsyncTransactionError>()));
    expect(notes.notes.all.count(), 0);
    expect(notes.database.autocommit, isTrue);
  });
}
