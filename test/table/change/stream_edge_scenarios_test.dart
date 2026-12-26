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
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress_bed.dart';

void main() {
  late LeaseTracker leases;
  late StressTables stress;

  setUp(() async {
    leases = LeaseTracker();
    stress = await initializeStress(leases: leases);
  });

  tearDown(() => leases.release());

  test('several streams of one table each read every change', () async {
    // Arrange
    final seen = [<int>[], <int>[], <int>[]];
    final subscriptions = seen
        .map((list) => stress.measures.all.stream().listen((rows) => list.add(rows.length)))
        .toList();
    await pumpEventQueue();

    // Act
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }

    // Assert
    expect(seen, [
      [0, 1, 2],
      [0, 1, 2],
      [0, 1, 2],
    ]);
  });

  test('a stream cancelled while it is given rows gives nothing more, and '
      'leaves the others going', () async {
    // Arrange
    final first = <int>[];
    final second = <int>[];
    late StreamSubscription<List<Measure>> cancelled;
    cancelled = stress.measures.all.stream().listen((rows) {
      first.add(rows.length);
      if (rows.isNotEmpty) {
        unawaited(cancelled.cancel());
      }
    });
    final kept = stress.measures.all.stream().listen((rows) => second.add(rows.length));
    await pumpEventQueue();

    // Act
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    await kept.cancel();

    // Assert
    expect(first, [0, 1]);
    expect(second, [0, 1, 2]);
  });

  test('a filtered stream reads again for a write of its table it does not '
      'match, and emits only when asked to emit every read', () async {
    // Arrange
    final seen = <int>[];
    final distinct = <int>[];
    final kept = stress.measures
        .where((o) => o.label.eq('followed'))
        .stream()
        .listen((rows) => distinct.add(rows.length));
    final subscription = stress.measures
        .where((o) => o.label.eq('followed'))
        .stream(isDistinct: false)
        .listen((rows) => seen.add(rows.length));
    await pumpEventQueue();

    // Act
    stress.measures.insert(const MeasureDraft(label: 'other'));
    await pumpEventQueue();
    await subscription.cancel();
    await kept.cancel();

    // Assert
    expect(seen, [0, 0]);
    expect(distinct, [0]);
  });

  test('another lease of the module is seen, SQL written by hand is not', () async {
    // Arrange
    final other = await initializeStress(leases: leases);
    final seen = <int>[];
    final subscription = stress.measures.all.stream().listen((rows) => seen.add(rows.length));
    await pumpEventQueue();

    // Act
    other.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    stress.database.execute('INSERT INTO stress_measures DEFAULT VALUES');
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(seen, [0, 1]);
  });

  test('a stream listened after its lease is released sends the typed error '
      'and ends', () async {
    // Arrange
    final released = StressTables();
    await released.initialize();
    final streamed = released.measures.all.stream();
    await released.dispose();
    final errors = <Object>[];
    final done = Completer<void>();

    // Act
    streamed.listen((_) {}, onError: errors.add, onDone: done.complete);
    await done.future.timeout(const Duration(seconds: 1));

    // Assert
    expect(errors.single, isA<NotInitializedError>());
  });

  test('a stream whose lease is released while another lease holds the '
      'database ends at the release', () async {
    // Arrange
    final follower = StressTables();
    await follower.initialize();
    final events = <String>[];
    final done = Completer<void>();
    follower.measures.all.stream().listen(
      (rows) => events.add('rows ${rows.length}'),
      onError: (Object error) => events.add('${error.runtimeType}'),
      onDone: done.complete,
    );
    await pumpEventQueue();

    // Act
    await follower.dispose();
    await done.future.timeout(const Duration(seconds: 1));

    // Assert
    expect(events, ['rows 0']);
  });

  test('every stream ends when the last lease closes the database', () async {
    // Arrange
    leases.release();
    final alone = StressTables();
    await alone.initialize(database: sqlite3.openInMemory());
    final done = Completer<void>();
    alone.measures.all.stream().listen((_) {}, onDone: done.complete);
    await pumpEventQueue();

    // Act
    await alone.dispose();
    await done.future.timeout(const Duration(seconds: 1));

    // Assert
    expect(Database.isInitialized.value, isFalse);
    stress = await initializeStress(leases: leases);
  });

  test('a thousand streams listened then cancelled leave no listener '
      'behind', () async {
    // Arrange
    final changes = TableChanges.of(stress.database);

    // Act
    for (var index = 0; index < 1000; index++) {
      final subscription = stress.measures.all.stream().listen((_) {});
      await subscription.cancel();
    }
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();

    // Assert
    expect(changes.isFollowed, isFalse);
  });

  test('a paused stream reads the rows once it resumes', () async {
    // Arrange
    final seen = <int>[];
    final subscription = stress.measures.all.stream().listen((rows) => seen.add(rows.length));
    await pumpEventQueue();
    subscription.pause();

    // Act
    stress.measures.insert(const MeasureDraft());
    await pumpEventQueue();
    final whilePaused = [...seen];
    subscription.resume();
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(whilePaused, [0]);
    expect(seen.last, 1);
  });

  test('a thousand quick writes, each awaited, read the rows each time '
      'in under 2 s', () async {
    // Arrange
    var reads = 0;
    final subscription = stress.measures.all.stream().listen((_) => reads++);
    await pumpEventQueue();
    final stopwatch = Stopwatch()..start();

    // Act
    for (var index = 0; index < 1000; index++) {
      stress.measures.insert(const MeasureDraft());
      await Future<void>.delayed(Duration.zero);
    }
    await pumpEventQueue();
    stopwatch.stop();
    await subscription.cancel();

    // Assert
    expect(reads, 1001);
    expect(stopwatch.elapsedMilliseconds, lessThan(2000));
  });
}
