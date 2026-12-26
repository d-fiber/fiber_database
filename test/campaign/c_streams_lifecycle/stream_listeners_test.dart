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
import 'package:fiber_database/src/table/change/follow_loop_guard.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/note.dart';
import '../../support/tables/notes_bed.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  group('listeners', () {
    test('ten thousand listens and cancels leave no listener behind', () async {
      // Arrange
      final changes = TableChanges.of(notes.database);
      final stream = notes.notes.all.stream();

      // Act
      for (var index = 0; index < 10000; index++) {
        final subscription = stream.listen((_) {});
        await subscription.cancel();
      }
      notes.notes.insert(const NoteDraft(text: 'after'));
      await pumpEventQueue();

      // Assert
      expect(changes.isFollowed, isFalse);
      expect(notes.lease.releaseCallbacks, 1);
    });

    test('ten thousand listens cancelled at once, in the same turn, leave '
        'no listener behind', () async {
      // Arrange
      final changes = TableChanges.of(notes.database);
      final subscriptions = [for (var index = 0; index < 10000; index++) notes.notes.all.stream().listen((_) {})];

      // Act
      await Future.wait([for (final subscription in subscriptions) subscription.cancel()]);

      // Assert
      expect(changes.isFollowed, isFalse);
      expect(notes.lease.releaseCallbacks, 1);
    });

    test('a thousand listeners each get the rows of one write once', () async {
      // Arrange
      final counts = List<int>.filled(1000, 0);
      final subscriptions = [
        for (var index = 0; index < 1000; index++) notes.notes.all.stream().listen((_) => counts[index]++),
      ];
      await pumpEventQueue();

      // Act
      notes.notes.insert(const NoteDraft(text: 'a'));
      await pumpEventQueue();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }

      // Assert
      expect(counts.toSet(), {2});
    });

    test('a listener that throws reaches the zone, and the rows go on to '
        'it and to the others', () async {
      // Arrange
      final errors = <Object>[];
      final thrower = <int>[];
      final other = <int>[];
      final subscriptions = <StreamSubscription<List<Note>>>[];
      await runZonedGuarded(() async {
        subscriptions
          ..add(
            notes.notes.all.stream().listen((rows) {
              thrower.add(rows.length);
              throw StateError('listener ${rows.length}');
            }),
          )
          ..add(notes.notes.all.stream().listen((rows) => other.add(rows.length)));
        await pumpEventQueue();

        // Act
        notes.notes.insert(const NoteDraft(text: 'a'));
        await pumpEventQueue();
      }, (error, _) => errors.add(error));
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }

      // Assert
      expect(thrower, [0, 1]);
      expect(other, [0, 1]);
      expect(errors, hasLength(2));
    });

    test('a listener that writes the table it follows at each value is '
        'stopped by an assert after a hundred in a row', () async {
      // Arrange
      var writes = 0;
      AssertionError? stopped;
      late StreamSubscription<List<Note>> subscription;

      // Act
      subscription = notes.notes.all.stream().listen((rows) {
        if (stopped != null || writes > 500) return;
        writes++;
        try {
          notes.notes.insert(NoteDraft(text: 'echo $writes'));
          // The loop guard reports through an assert, which this test reads.
          // ignore: avoid_catching_errors
        } on AssertionError catch (error) {
          stopped = error;
        }
      });
      await pumpEventQueue(times: 2000);
      await subscription.cancel();

      // Assert
      expect(stopped, isNotNull);
      expect(stopped!.message.toString(), contains('notes_notes'));
      expect(writes, FollowLoopGuard.limit + 1);
    });

    test('a listener that writes back once in a while, the event loop going '
        'idle between, is never stopped', () async {
      // Arrange
      var writes = 0;
      final subscription = notes.notes.all.stream().listen((rows) {
        if (rows.length.isOdd && writes < 300) {
          writes++;
          notes.notes.insert(NoteDraft(text: 'echo $writes'));
        }
      });

      // Act
      for (var index = 0; index < 300; index++) {
        notes.notes.insert(NoteDraft(text: 'tap $index'));
        await Future<void>.delayed(Duration.zero);
      }
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(writes, greaterThan(FollowLoopGuard.limit));
    });

    test('a paused listener reads the rows once when it resumes, not once '
        'per write made while paused', () async {
      // Arrange
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();
      subscription.pause();

      // Act
      for (var index = 0; index < 100; index++) {
        notes.notes.insert(NoteDraft(text: 'p$index'));
        await pumpEventQueue();
      }
      final reads = sizes.length;
      subscription.resume();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(reads, 1);
      expect(sizes, [0, 100]);
    });

    test('a listener paused with a future resumes with the rows of now', () async {
      // Arrange
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length));
      await pumpEventQueue();
      final resume = Completer<void>();

      // Act
      subscription.pause(resume.future);
      notes.notes.insert(const NoteDraft(text: 'a'));
      await pumpEventQueue();
      notes.notes.insert(const NoteDraft(text: 'b'));
      await pumpEventQueue();
      resume.complete();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes, [0, 2]);
    });

    test('a listener paused before its first rows gets them on resume', () async {
      // Arrange
      final sizes = <int>[];
      final subscription = notes.notes.all.stream().listen((rows) => sizes.add(rows.length))..pause();

      // Act
      notes.notes.insert(const NoteDraft(text: 'a'));
      await pumpEventQueue();
      subscription.resume();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(sizes.last, 1);
    });

    test('a broadcast of the stream shares one read among its listeners', () async {
      // Arrange
      var reads = 0;
      final shared = notes.notes.all.stream().map((rows) {
        reads++;
        return rows;
      }).asBroadcastStream();
      final first = shared.listen((_) {});
      final second = shared.listen((_) {});
      await pumpEventQueue();

      // Act
      notes.notes.insert(const NoteDraft(text: 'a'));
      await pumpEventQueue();
      await first.cancel();
      await second.cancel();

      // Assert
      expect(reads, 2);
    });
  });

  group('errors of a read', () {
    test('a row the model cannot read is an error of the stream, which goes '
        'on with the next read', () async {
      // Arrange
      final events = <String>[];
      final subscription = notes.notes.all.stream().listen(
        (rows) => events.add('rows ${rows.length}'),
        onError: (Object error) => events.add('${error.runtimeType}'),
      );
      await pumpEventQueue();

      // Act
      notes.database.execute("INSERT INTO notes_notes (text, priority) VALUES ('bad', 'gone')");
      notes.notes.insert(const NoteDraft(text: 'good'));
      await pumpEventQueue();
      notes.database.execute("DELETE FROM notes_notes WHERE text = 'bad'");
      notes.notes.insert(const NoteDraft(text: 'good again'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(events, ['rows 0', 'DatabaseUnknownValueError', 'rows 2']);
    });

    test('the same rows after an error are given again', () async {
      // Arrange
      final events = <String>[];
      final subscription = notes.notes.all.stream().listen(
        (rows) => events.add('rows ${rows.length}'),
        onError: (Object error) => events.add('error'),
      );
      await pumpEventQueue();
      notes.database.execute("INSERT INTO notes_notes (text, priority) VALUES ('bad', 'gone')");
      notes.notes.insert(const NoteDraft(text: 'x'));
      await pumpEventQueue();

      // Act
      notes.database.execute("DELETE FROM notes_notes WHERE text = 'bad'");
      notes.notes.where((o) => o.text.eq('x')).delete();
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(events, ['rows 0', 'error', 'rows 0']);
    });

    test('a first read that throws is an error, and the stream goes on', () async {
      // Arrange
      notes.database.execute("INSERT INTO notes_notes (text, priority) VALUES ('bad', 'gone')");
      final events = <String>[];

      // Act
      final subscription = notes.notes.all.stream().listen(
        (rows) => events.add('rows ${rows.length}'),
        onError: (Object error) => events.add('error'),
      );
      await pumpEventQueue();
      notes.database.execute('DELETE FROM notes_notes');
      notes.notes.insert(const NoteDraft(text: 'fixed'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(events, ['error', 'rows 1']);
    });

    test('a stream with cancelOnError ends at the first error', () async {
      // Arrange
      notes.database.execute("INSERT INTO notes_notes (text, priority) VALUES ('bad', 'gone')");
      final changes = TableChanges.of(notes.database);
      final errors = <Object>[];

      // Act
      notes.notes.all.stream().listen((_) {}, onError: errors.add, cancelOnError: true);
      await pumpEventQueue();

      // Assert
      expect(errors.single, isA<DatabaseUnknownValueError>());
      expect(changes.isFollowed, isFalse);
    });
  });

  group('equal rows', () {
    test('a write that leaves the rows equal gives them again when the '
        'stream asks for every read', () async {
      // Arrange
      final note = notes.notes.insert(const NoteDraft(text: 'same')).orThrow();
      final seen = <List<Note>>[];
      final subscription = notes.notes.all.stream(isDistinct: false).listen(seen.add);
      await pumpEventQueue();

      // Act
      notes.notes.update(note);
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, hasLength(2));
      expect(identical(seen.first, seen.last), isFalse);
      expect(seen.first.single.text, seen.last.single.text);
    });

    test('distinct on equal rows drops the second read', () async {
      // Arrange
      final note = notes.notes.insert(const NoteDraft(text: 'same')).orThrow();
      final seen = <List<String>>[];
      final subscription = notes.notes.all
          .stream()
          .map((rows) => [for (final row in rows) row.text].join(','))
          .distinct()
          .listen((joined) => seen.add([joined]));
      await pumpEventQueue();

      // Act
      notes.notes.update(note);
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(seen, hasLength(1));
    });
  });
}
