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
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress/node.dart';
import '../../support/tables/stress_bed.dart';

void main() {
  late LeaseTracker leases;
  late StressTables stress;
  late List<int> seen;
  late StreamSubscription<List<Measure>> subscription;

  setUp(() async {
    leases = LeaseTracker();
    stress = await initializeStress(leases: leases);
    seen = [];
    subscription = stress.measures.all.stream().listen((rows) => seen.add(rows.length));
    await pumpEventQueue();
    seen.clear();
  });

  tearDown(() async {
    await subscription.cancel();
    leases.release();
  });

  const boom = Boom();

  test('three nested transactions, the middle one rolled back, keep the '
      'outer and lose the middle with what it holds', () {
    // Arrange
    final measures = stress.measures;

    // Act
    stress.transaction(() {
      measures.insert(const MeasureDraft(label: 'outer'));
      try {
        stress.transaction(() {
          measures.insert(const MeasureDraft(label: 'middle'));
          stress.transaction(() => measures.insert(const MeasureDraft(label: 'inner')));
          throw boom;
        });
      } on Boom {
        measures.insert(const MeasureDraft(label: 'after'));
      }
    });

    // Assert
    expect(measures.order(column: (o) => o.id).get().map((row) => row.label).toList(), ['outer', 'after']);
  });

  test('a transaction that throws rethrows the same object and keeps '
      'nothing', () {
    // Arrange
    Object? caught;

    // Act
    try {
      stress.transaction(() {
        stress.measures.insert(const MeasureDraft());
        throw boom;
      });
    } on Boom catch (error) {
      caught = error;
    }

    // Assert
    expect(identical(caught, boom), isTrue);
    expect(stress.measures.all.count(), 0);
    expect(stress.database.autocommit, isTrue);
  });

  test('the writes of a transaction are read inside it before it '
      'commits', () {
    // Arrange
    final counts = <int>[];

    // Act
    stress.transaction(() {
      stress.measures.insert(const MeasureDraft());
      counts.add(stress.measures.all.count());
      stress.transaction(() {
        stress.measures.insert(const MeasureDraft());
        counts.add(stress.measures.all.count());
      });
    });

    // Assert
    expect(counts, [1, 2]);
  });

  test('an action that throws after an await is refused, keeps nothing and '
      'leaves no error unhandled', () async {
    // Arrange
    Future<void> action() async {
      stress.measures.insert(const MeasureDraft());
      await Future<void>.delayed(Duration.zero);
      throw boom;
    }

    // Act
    void run() => stress.transaction(action);

    // Assert
    expect(run, throwsA(isA<DatabaseAsyncTransactionError>()));
    await pumpEventQueue();
    expect(stress.measures.all.count(), 0);
  });

  test('a stream reads once after the outermost commit, whatever the number '
      'of writes and savepoints', () async {
    // Arrange
    final measures = stress.measures;

    // Act
    stress.transaction(() {
      for (var index = 0; index < 10; index++) {
        stress.transaction(() => measures.insert(const MeasureDraft()));
      }
    });
    await pumpEventQueue();

    // Assert
    expect(seen, [10]);
  });

  test('a stream reads nothing for a rolled back transaction, nor for a '
      'savepoint rolled back inside one that commits', () async {
    // Arrange
    final nodes = <int>[];
    final nodesSubscription = stress.nodes.all.stream().listen((rows) => nodes.add(rows.length));
    await pumpEventQueue();
    nodes.clear();

    // Act
    try {
      stress.transaction(() {
        stress.measures.insert(const MeasureDraft());
        throw boom;
      });
    } on Boom {
      stress.transaction(() {
        try {
          stress.transaction(() {
            stress.measures.insert(const MeasureDraft());
            throw boom;
          });
        } on Boom {
          stress.nodes.insert(const Node(id: 'a'));
        }
      });
    }
    await pumpEventQueue();
    await nodesSubscription.cancel();

    // Assert
    expect(seen, isEmpty);
    expect(nodes, [1]);
  });

  test('a burst of writes outside any transaction reads the rows once', () async {
    // Arrange
    final measures = stress.measures;

    // Act
    for (var index = 0; index < 1000; index++) {
      measures.insert(const MeasureDraft());
    }
    await pumpEventQueue();

    // Assert
    expect(seen, [1000]);
  });

  test('a rejected write inside a transaction leaves it going', () {
    // Arrange
    stress.nodes.insert(const Node(id: 'a'));

    // Act
    final results = stress.transaction(
      () => [
        stress.nodes.insert(const Node(id: 'a')),
        stress.nodes.all.insert(const [Node(id: 'b'), Node(id: 'a')]),
        stress.nodes.insert(const Node(id: 'c')),
      ],
    );

    // Assert
    expect(results.map((result) => result.isWritten).toList(), [false, false, true]);
    expect(stress.nodes.order(column: (o) => o.id).get().map((node) => node.id), ['a', 'c']);
  });
}

/// The exception the actions of these tests throw.
final class Boom implements Exception {
  /// The exception.
  const Boom();
}
