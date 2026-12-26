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
import '../../support/tables/notes_bed.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  Stream<List<String>> texts() =>
      notes.notes.order(column: (o) => o.id).stream().map((rows) => rows.map((row) => row.text).toList());

  group('the first rows', () {
    test('are read when the listener starts, not when the stream is made', () async {
      // Arrange
      final stream = texts();
      notes.notes.insert(const NoteDraft(text: 'before listen'));
      final seen = <List<String>>[];

      // Act
      final subscription = stream.listen(seen.add);
      notes.notes.insert(const NoteDraft(text: 'after listen'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, [
        ['before listen'],
        ['before listen', 'after listen'],
      ]);
    });

    test('come in a microtask, never inside listen', () async {
      // Arrange
      final events = <String>[];

      // Act
      final subscription = texts().listen((_) => events.add('rows'));
      events.add('after listen');
      scheduleMicrotask(() => events.add('microtask'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(events, ['after listen', 'rows', 'microtask']);
    });

    test('come before a timer of zero', () async {
      // Arrange
      final events = <String>[];
      Timer.run(() => events.add('timer'));

      // Act
      final subscription = texts().listen((_) => events.add('rows'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(events, ['rows', 'timer']);
    });

    test('of two listeners come in the order they listened', () async {
      // Arrange
      final events = <String>[];

      // Act
      final first = texts().listen((_) => events.add('first'));
      final second = texts().listen((_) => events.add('second'));
      await pumpEventQueue();
      await first.cancel();
      await second.cancel();

      // Assert
      expect(events, ['first', 'second']);
    });
  });

  group('the writes of one run of the event loop', () {
    test('a thousand inserts in a loop read the rows again once', () async {
      // Arrange
      var reads = 0;
      final subscription = notes.notes.all.stream().listen((_) => reads++);
      await pumpEventQueue();

      // Act
      for (var index = 0; index < 1000; index++) {
        notes.notes.insert(NoteDraft(text: 'n$index'));
      }
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 2);
    });

    test('inserts split by awaits read the rows once per await', () async {
      // Arrange
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      for (var batch = 0; batch < 3; batch++) {
        for (var index = 0; index < 10; index++) {
          notes.notes.insert(NoteDraft(text: 'b$batch-$index'));
        }
        await pumpEventQueue();
      }
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 10, 20, 30]);
    });

    test('writes in a microtask after the announcement read once more', () async {
      // Arrange
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      notes.notes.insert(const NoteDraft(text: 'a'));
      scheduleMicrotask(() => notes.notes.insert(const NoteDraft(text: 'b')));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes.first, 0);
      expect(sizes.last, 2);
    });

    test('a write before any listener is never announced later', () async {
      // Arrange
      notes.notes.insert(const NoteDraft(text: 'unfollowed'));
      var reads = 0;

      // Act
      final subscription = notes.notes.all.stream().listen((_) => reads++);
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 1);
    });
  });

  group('transactions', () {
    test('the rows of a commit come after it, never in the middle', () async {
      // Arrange
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      notes.transaction(() {
        notes.notes.insert(const NoteDraft(text: 'a'));
        notes.transaction(() => notes.notes.insert(const NoteDraft(text: 'b')));
        notes.notes.insert(const NoteDraft(text: 'c'));
      });
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 3]);
    });

    test('a savepoint rolled back inside a commit leaves only the commit', () async {
      // Arrange
      final seen = <List<String>>[];
      final subscription = texts().listen(seen.add);
      await pumpEventQueue();

      // Act
      notes.transaction(() {
        notes.notes.insert(const NoteDraft(text: 'kept'));
        try {
          notes.transaction(() {
            notes.notes.insert(const NoteDraft(text: 'undone'));
            throw const FormatException('inner');
          });
        } on FormatException {
          // The inner transaction is undone on purpose.
        }
      });
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, [
        <String>[],
        ['kept'],
      ]);
    });

    test('a savepoint rolled back alone in a commit gives nothing', () async {
      // Arrange
      var reads = 0;
      final subscription = notes.notes.all.stream().listen((_) => reads++);
      await pumpEventQueue();

      // Act
      notes.transaction(() {
        notes.folders.insert(const FolderDraft('other table'));
        try {
          notes.transaction(() {
            notes.notes.insert(const NoteDraft(text: 'undone'));
            throw const FormatException('inner');
          });
        } on FormatException {
          // The inner transaction is undone on purpose.
        }
      });
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 1);
    });

    test('a rollback of an outer transaction drops the commits nested in it', () async {
      // Arrange
      var reads = 0;
      final subscription = notes.notes.all.stream().listen((_) => reads++);
      await pumpEventQueue();

      // Act
      expect(
        () => notes.transaction(() {
          notes.transaction(() => notes.notes.insert(const NoteDraft(text: 'a')));
          throw const FormatException('outer');
        }),
        throwsFormatException,
      );
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 1);
    });

    test('a rejected write inside a commit is not announced on its own', () async {
      // Arrange
      notes.folders.insert(const FolderDraft('home'));
      var reads = 0;
      final subscription = notes.folders.all.stream().listen((_) => reads++);
      await pumpEventQueue();

      // Act
      notes.transaction(() => notes.folders.insert(const FolderDraft('home')));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 1);
    });

    test('an async action, refused, gives nothing', () async {
      // Arrange
      var reads = 0;
      final subscription = notes.notes.all.stream().listen((_) => reads++);
      await pumpEventQueue();

      // Act
      expect(
        () => notes.transaction(() async {
          notes.notes.insert(const NoteDraft(text: 'a'));
        }),
        throwsA(anything),
      );
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 1);
      expect(notes.notes.all.count(), 0);
    });

    test('a listener that starts inside a transaction rolled back reads the '
        'rows again after it', () async {
      // Arrange
      final seen = <List<String>>[];
      StreamSubscription<List<String>>? subscription;

      // Act
      expect(
        () => notes.transaction(() {
          notes.notes.insert(const NoteDraft(text: 'never kept'));
          subscription = texts().listen(seen.add);
          throw const FormatException('undo');
        }),
        throwsFormatException,
      );
      await pumpEventQueue();
      await subscription?.cancel();

      // Assert
      expect(seen.last, isEmpty);
    });
  });
}
