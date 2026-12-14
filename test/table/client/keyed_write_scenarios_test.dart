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
import '../../support/statements.dart';
import '../../support/tables/stress/counter.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/priority_label.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/tables/values/priority.dart';

void main() {
  late LeaseTracker leases;
  late StressTables stress;

  setUp(() async {
    leases = LeaseTracker();
    stress = await openStress(leases: leases);
  });

  tearDown(() => leases.releaseAll());

  const key = CounterKey(level: Priority.high, day: 3);

  Counter counter({int hits = 1}) => Counter(level: Priority.high, day: 3, hits: hits);

  group('an update by key', () {
    test('sets and adds to the columns of the row of its key only', () {
      // Arrange
      final first = stress.measures.insert(const MeasureDraft(label: 'a')).orThrow();
      final second = stress.measures.insert(const MeasureDraft(label: 'b')).orThrow();

      // Act
      final result = stress.measures.updateByKey(
        key: first.id,
        values: (o) => o
          ..label('x')
          ..incrementScore(2)
          ..incrementScore(3),
      );

      // Assert
      expect(result, isA<Written<int>>());
      expect((result as Written<int>).value, 1);
      expect(stress.measures.find(first.id)?.label, 'x');
      expect(stress.measures.find(first.id)?.score, 5);
      expect(stress.measures.find(second.id)?.label, 'b');
    });

    test('answers 0 for a key that names no row', () {
      // Act
      final result = stress.measures.updateByKey(key: 42, values: (o) => o.label('x'));

      // Assert
      expect((result as Written<int>).value, 0);
    });

    test('runs one statement text for every update of the same columns', () {
      // Arrange
      final row = stress.measures.insert(const MeasureDraft()).orThrow();

      // Act
      final statements = statementsDuring(
        database: stress.lease.database,
        action: () {
          for (var index = 0; index < 3; index++) {
            stress.measures.updateByKey(
              key: row.id,
              values: (o) => o
                ..incrementScore(1)
                ..label('$index'),
            );
          }
        },
      );

      // Assert
      expect(statements, hasLength(3));
      expect(statements.toSet(), hasLength(1));
      expect(statements.first, isNot(contains('rowid')));
      expect(stress.measures.find(row.id)?.score, 3);
    });

    test('throws when it sets nothing', () {
      // Act
      void update() => stress.measures.updateByKey(key: 1, values: (o) => o);

      // Assert
      expect(update, throwsA(isA<DatabaseEmptyUpdateError>()));
    });

    test('writes a row of a key of an enum and an int', () {
      // Arrange
      stress.counters.insert(counter()).orThrow();

      // Act
      stress.counters.updateByKey(key: key, values: (o) => o.incrementHits(4)).orThrow();

      // Assert
      expect(stress.counters.find(key)?.hits, 5);
    });
  });

  group('an upsert that writes a typed update on a conflict', () {
    test('inserts the draft, then adds to the row stored', () {
      // Act
      final inserted = stress.counters
          .upsertBy(draft: counter(), onConflict: (c) => [c.level, c.day], onUpdate: (u) => u.incrementHits(1))
          .orThrow();
      final updated = stress.counters
          .upsertBy(
            draft: counter(),
            onConflict: (c) => [c.level, c.day],
            onUpdate: (u) => u
              ..incrementHits(1)
              ..spent(const Duration(seconds: 2)),
          )
          .orThrow();

      // Assert
      expect(inserted.hits, 1);
      expect(updated.hits, 2);
      expect(updated.spent, const Duration(seconds: 2));
      expect(stress.counters.all.count(), 1);
    });

    test('mergeBy writes without reading the row back', () {
      // Act
      final statements = statementsDuring(
        database: stress.lease.database,
        action: () {
          for (var index = 0; index < 3; index++) {
            stress.counters
                .mergeBy(
                  draft: counter(hits: 2),
                  onConflict: (c) => [c.level, c.day],
                  onUpdate: (u) => u.incrementHits(2),
                )
                .orThrow();
          }
        },
      );

      // Assert
      expect(stress.counters.find(key)?.hits, 6);
      expect(statements.where((sql) => sql.contains('RETURNING')), isEmpty);
      expect(statements.toSet(), hasLength(1));
    });

    test('a conflict on columns no unique index covers throws', () {
      // Act
      void merge() =>
          stress.counters.mergeBy(draft: counter(), onConflict: (c) => [c.day], onUpdate: (u) => u.incrementHits(1));

      // Assert
      expect(merge, throwsA(isA<DatabaseNotUniqueError>()));
    });

    test('a conflict on the key of one column is accepted', () {
      // Arrange
      stress.priorityLabels.insert(const PriorityLabel(level: Priority.low, text: 'a')).orThrow();

      // Act
      final stored = stress.priorityLabels
          .upsertBy(
            draft: const PriorityLabel(level: Priority.low, text: 'b'),
            onConflict: (l) => [l.level],
            onUpdate: (u) => u.text('c'),
          )
          .orThrow();

      // Assert
      expect(stored.text, 'c');
    });
  });

  group('a table without row id', () {
    test('is created WITHOUT ROWID', () {
      // Act
      final sql =
          stress.lease.database.select("SELECT sql FROM sqlite_master WHERE name = 'stress_counters'").single['sql']
              as String;

      // Assert
      expect(sql, endsWith('STRICT, WITHOUT ROWID'));
    });

    test('reads, updates and deletes its rows by an enum key', () {
      // Arrange
      for (final level in Priority.values) {
        stress.priorityLabels.insert(PriorityLabel(level: level, text: level.name)).orThrow();
      }

      // Act
      stress.priorityLabels.where((l) => l.level.eq(Priority.normal)).update((o) => o.text('middle')).orThrow();
      stress.priorityLabels.where((l) => l.text.neq('low')).order(column: (l) => l.text).limit(1).delete().orThrow();
      stress.priorityLabels.deleteEach([Priority.low]).orThrow();

      // Assert
      expect(stress.priorityLabels.find(Priority.normal)?.text, 'middle');
      expect(stress.priorityLabels.find(Priority.high), isNull);
      expect(stress.priorityLabels.all.count(), 1);
    });

    test('updates the rows a bounded query reads by their key', () {
      // Arrange
      for (var day = 0; day < 4; day++) {
        stress.counters.insert(Counter(level: Priority.low, day: day)).orThrow();
      }

      // Act
      final changed = stress.counters
          .where((c) => c.level.eq(Priority.low))
          .order(column: (c) => c.day, isDescending: true)
          .limit(2)
          .update((o) => o.incrementHits(1))
          .orThrow();

      // Assert
      expect(changed, 2);
      expect([for (final row in stress.counters.order(column: (c) => c.day).get()) row.hits], [0, 0, 1, 1]);
    });

    test('refuses a page, which follows the row ids', () {
      // Act
      void page() => stress.counters.page(const TablePageRequest(size: 2));

      // Assert
      expect(page, throwsA(isA<DatabaseWithoutRowIdError>()));
    });
  });

  group('converted columns', () {
    test('keep a list of enums and a JSON object, and take the stored '
        'default', () {
      // Arrange
      stress.lease.database.execute("INSERT INTO stress_counters (level, day) VALUES ('low', 9)");

      // Act
      stress.counters
          .insert(
            const Counter(
              level: Priority.normal,
              day: 1,
              seen: [Priority.low, Priority.high],
              extra: {'a': 1, 'b': 'two'},
            ),
          )
          .orThrow();

      // Assert
      final stored = stress.counters.find(const CounterKey(level: Priority.normal, day: 1));
      expect(stored?.seen, [Priority.low, Priority.high]);
      expect(stored?.extra, {'a': 1, 'b': 'two'});
      expect(stress.counters.find(const CounterKey(level: Priority.low, day: 9))?.spent, Duration.zero);
    });
  });
}
