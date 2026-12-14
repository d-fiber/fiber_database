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

import 'package:fiber_database/fiber_database.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress_bed.dart';

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.releaseAll());

  group('the end of a stream', () {
    test('comes when its tables close, while another module keeps the '
        'database open and writes nothing', () async {
      // Arrange
      await openStress(leases: leases);
      final notes = await NotesTables.open();
      final changes = TableChanges.of(notes.database);
      final events = <String>[];
      final done = Completer<void>();
      notes.notes.all.stream().listen(
        (rows) => events.add('rows ${rows.length}'),
        onError: (Object error) => events.add('${error.runtimeType}'),
        onDone: done.complete,
      );
      await pumpEventQueue();

      // Act
      notes.close();
      await done.future.timeout(const Duration(seconds: 1));

      // Assert
      expect(events, ['rows 0']);
      expect(changes.isWatched, isFalse);
      expect(Database.isInitialized.value, isTrue);
    });

    test('comes for every kind of query of the closed tables', () async {
      // Arrange
      await openStress(leases: leases);
      final notes = await NotesTables.open();
      final changes = TableChanges.of(notes.database);
      final streams = <Stream<Object?>>[
        notes.notes.all.stream(),
        notes.notes.all.select((o) => o.text).stream(),
        notes.notes.groupBy((o) => o.priority).count().stream(),
        notes.notes.join(other: notes.folders, on: (first, second) => first.folderId.eqColumn(second.id)).stream(),
      ];
      final ends = [for (final stream in streams) stream.drain<void>()];
      await pumpEventQueue();

      // Act
      notes.close();
      await Future.wait(ends).timeout(const Duration(seconds: 1));

      // Assert
      expect(changes.isWatched, isFalse);
      expect(notes.lease.releaseCallbacks, 0);
    });

    test('leaves the streams of another lease of the same module going', () async {
      // Arrange
      final kept = await openNotes(leases: leases);
      final closed = await NotesTables.open();
      final sizes = <int>[];
      final subscription = kept.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      closed.close();
      kept.notes.insert(const NoteDraft(text: 'a'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 1]);
    });

    test('comes when the database closes, a read waiting in its microtask '
        'is dropped', () async {
      // Arrange
      final notes = await NotesTables.open(database: sqlite3.openInMemory());
      final events = <String>[];
      final done = Completer<void>();
      notes.notes.all.stream().listen(
        (rows) => events.add('rows ${rows.length}'),
        onError: (Object error) => events.add('${error.runtimeType}'),
        onDone: done.complete,
      );
      await pumpEventQueue();

      // Act
      notes.notes.insert(const NoteDraft(text: 'a'));
      notes.close();
      await done.future.timeout(const Duration(seconds: 1));

      // Assert
      expect(events, ['rows 0']);
    });

    test('a listener that closes the tables while it is given rows ends '
        'cleanly', () async {
      // Arrange
      final notes = await NotesTables.open(database: sqlite3.openInMemory());
      final events = <String>[];
      final done = Completer<void>();

      // Act
      notes.notes.all.stream().listen(
        (rows) {
          events.add('rows ${rows.length}');
          notes.close();
        },
        onError: (Object error) => events.add('${error.runtimeType}'),
        onDone: done.complete,
      );
      await done.future.timeout(const Duration(seconds: 1));

      // Assert
      expect(events, ['rows 0']);
      expect(Database.isInitialized.value, isFalse);
    });

    test('a stream made after the close gives the typed error, then ends', () async {
      // Arrange
      final notes = await NotesTables.open(database: sqlite3.openInMemory());
      notes.close();
      final events = <String>[];
      final done = Completer<void>();

      // Act
      notes.notes.all.stream().listen(
        (rows) => events.add('rows'),
        onError: (Object error) => events.add('${error.runtimeType}'),
        onDone: done.complete,
      );
      await done.future.timeout(const Duration(seconds: 1));

      // Assert
      expect(events, ['DatabaseLeaseReleasedError']);
    });

    test('a stream made before the close and listened after it gives the '
        'typed error, then ends, even when the database opened again', () async {
      // Arrange
      final notes = await NotesTables.open(database: sqlite3.openInMemory());
      final stream = notes.notes.all.stream();
      notes.close();
      await openNotes(leases: leases);
      final events = <String>[];
      final done = Completer<void>();

      // Act
      stream.listen(
        (rows) => events.add('rows'),
        onError: (Object error) => events.add('${error.runtimeType}'),
        onDone: done.complete,
      );
      await done.future.timeout(const Duration(seconds: 1));

      // Assert
      expect(events, ['DatabaseLeaseReleasedError']);
    });

    test('a stream of a database that opened again does not see the old '
        'tables close', () async {
      // Arrange
      final first = await NotesTables.open(database: sqlite3.openInMemory());
      first.close();
      final second = await openNotes(leases: leases);
      final sizes = <int>[];
      final subscription = second.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      first.close();
      second.notes.insert(const NoteDraft(text: 'a'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 1]);
    });

    test('a paused listener still ends when the tables close', () async {
      // Arrange
      final notes = await NotesTables.open(database: sqlite3.openInMemory());
      final done = Completer<void>();
      final subscription = notes.notes.all.stream().listen((_) {}, onDone: done.complete);
      await pumpEventQueue();
      subscription.pause();

      // Act
      notes.close();
      subscription.resume();
      await done.future.timeout(const Duration(seconds: 1));
      await subscription.cancel();

      // Assert
      expect(Database.isInitialized.value, isFalse);
    });
  });

  group('a stream of another module', () {
    test('ends with its own tables only', () async {
      // Arrange
      final stress = await openStress(leases: leases);
      final notes = await NotesTables.open();
      final sizes = <int>[];
      final subscription = stress.measures.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();

      // Act
      notes.close();
      stress.measures.insert(const MeasureDraft());
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 1]);
    });
  });
}
