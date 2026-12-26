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

import 'package:fiber_database/schema_history.dart';
import 'package:fiber_database/src/schema/comparison/schema_comparison.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/builder/sources.dart';
import '../support/builder/tables_fixture.dart';
import '../support/scenario_support.dart';
import '../support/tables/stress/counter.dart';
import '../support/tables/stress/database.tables.g.dart';
import '../support/tables/stress/measure.dart';
import '../support/tables/stress_bed.dart';
import '../support/tables/values/priority.dart';

/// Runs [action] and answers how long it took, in microseconds.
int timedMicros(void Function() action) {
  final stopwatch = Stopwatch()..start();
  action();
  return stopwatch.elapsedMicroseconds;
}

/// Runs [action] and answers how long it took, in milliseconds.
int timed(void Function() action) {
  final stopwatch = Stopwatch()..start();
  action();
  return stopwatch.elapsedMilliseconds;
}

void main() {
  group('the typed tables', () {
    late LeaseTracker leases;
    late StressTables stress;

    setUp(() async {
      leases = LeaseTracker();
      stress = await initializeStress(leases: leases);
    });

    tearDown(() => leases.release());

    List<MeasureDraft> drafts(int count) => [
      for (var index = 0; index < count; index++)
        MeasureDraft(
          label: 'row $index',
          rank: (index * 7919) % count,
          weight: (index * 7919) % count,
          count: index.isEven ? index : null,
        ),
    ];

    test('a hundred thousand rows written with all.insert take under 15 s', () {
      // Arrange
      final rows = drafts(100000);

      // Act
      final elapsed = timed(() => stress.measures.all.insert(rows).orThrow());

      // Assert
      expect(stress.measures.all.count(), 100000);
      expect(elapsed, lessThan(15000));
    });

    test('a filtered and ordered query of a hundred thousand rows takes '
        'under 3 s with or without an index', () {
      // Arrange
      stress.measures.all.insert(drafts(100000)).orThrow();

      // Act
      late List<Measure> indexed;
      late List<Measure> plain;
      final withIndex = timed(
        () => indexed = stress.measures
            .where((o) => o.rank.between(low: 1000, high: 60999))
            .order(column: (o) => o.rank)
            .get(),
      );
      final withoutIndex = timed(
        () => plain = stress.measures
            .where((o) => o.weight.between(low: 1000, high: 60999))
            .order(column: (o) => o.weight)
            .get(),
      );

      // Assert
      expect(indexed, hasLength(60000));
      expect(plain, hasLength(60000));
      expect(indexed.map((row) => row.id).toList(), plain.map((row) => row.id).toList());
      expect(withIndex, lessThan(3000));
      expect(withoutIndex, lessThan(3000));
    });

    test('ten thousand updates by key in one transaction take under 5 s', () {
      // Arrange
      final rows = stress.measures.all.insert(drafts(10000)).orThrow();

      // Act
      final elapsed = timed(
        () => stress.transaction(() {
          for (final row in rows) {
            stress.measures.update(Measure(id: row.id, label: 'updated', score: row.score + 1));
          }
        }),
      );

      // Assert
      expect(stress.measures.where((o) => o.label.eq('updated')).count(), 10000);
      expect(elapsed, lessThan(5000));
    });

    test('an update by key and a counter merged by key cost at most three '
        'times the statement prepared by hand', () {
      // Arrange
      const count = 20000;
      const rounds = 3;
      final rows = stress.measures.all.insert(drafts(100)).orThrow();
      final database = stress.lease.database;
      final update = database.prepare('UPDATE stress_measures SET score = score + ? WHERE id = ?');
      final merge = database.prepare(
        'INSERT INTO stress_counters (level, day, hits, spent_ms, seen, '
        'extra) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (level, day) DO UPDATE '
        'SET hits = hits + ?',
      );
      addTearDown(update.close);
      addTearDown(merge.close);
      int best(void Function(int index) write) => [
        for (var round = 0; round < rounds; round++)
          timedMicros(() {
            for (var index = 0; index < count; index++) {
              write(index);
            }
          }),
      ].reduce((a, b) => a < b ? a : b);

      // Act
      final rawUpdate = best((index) => update.execute([1, rows[index % 100].id]));
      final typedUpdate = best((index) => stress.measures.key(rows[index % 100].id).update((o) => o.incrementScore(1)));
      final rawMerge = best((index) => merge.execute(['low', index % 50, 1, 0, null, null, 1]));
      final typedMerge = best(
        (index) => stress.counters
            .unique((c) => [c.level, c.day])
            .merge(
              Counter(level: Priority.high, day: index % 50, hits: 1),
              onUpdate: (u) => u.incrementHits(1),
            ),
      );

      // Assert
      expect(typedUpdate, lessThan(rawUpdate * 3));
      expect(typedMerge, lessThan(rawMerge * 3));
      expect(stress.counters.key(const CounterKey(level: Priority.high, day: 0)).get()?.hits, count * rounds ~/ 50);
    });

    test('ten thousand filtered updates that add take under 5 s', () {
      // Arrange
      final rows = stress.measures.all.insert(drafts(10000)).orThrow();

      // Act
      final elapsed = timed(
        () => stress.transaction(() {
          for (final row in rows) {
            stress.measures.where((o) => o.id.eq(row.id)).update((o) => o.incrementScore(1));
          }
        }),
      );

      // Assert
      expect(stress.measures.where((o) => o.score.eq(1)).count(), 10000);
      expect(elapsed, lessThan(5000));
    });
  });

  test('a column with a default added to a hundred thousand rows takes '
      'under 1 s', () {
    // Arrange
    const before = TableSchema(
      name: 'grow_item',
      columns: [
        ColumnSchema(name: 'id', kind: ValueKind.integer, isRequired: true, isPrimary: true, isAutoIncrement: true),
        ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: true),
      ],
    );
    final after = TableSchema(
      name: 'grow_item',
      columns: [
        ...before.columns,
        const ColumnSchema(name: 'views', kind: ValueKind.integer, isRequired: true, defaultSql: '0', isIndexed: true),
      ],
    );
    final database = sqlite3.openInMemory();
    addTearDown(database.close);
    before.createStatements.forEach(database.execute);
    database
      ..execute('BEGIN')
      ..execute(
        'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n '
        "WHERE i < 100000) INSERT INTO grow_item (text) SELECT 'row' FROM n",
      )
      ..execute('COMMIT');
    final statements = [
      for (final difference in SchemaComparison(module: 'grow', previous: const [before], current: [after]).differences)
        ...?difference.statements,
    ];

    // Act
    final elapsed = timed(() {
      database.execute('BEGIN');
      statements.forEach(database.execute);
      database.execute('COMMIT');
    });

    // Assert
    expect(statements, hasLength(2));
    expect(database.select('SELECT sum(views) AS total FROM grow_item').single['total'], 0);
    expect(elapsed, lessThan(1000));
  });

  test('the builder writes fifty tables of thirty columns in under 30 s, '
      'and builds them again with no change in under 15 s', () async {
    // Arrange
    final fixture = await TablesFixture.create();
    addTearDown(fixture.dispose);
    final classes = [for (var index = 0; index < 50; index++) 'Table$index'];
    final models = modelFile(
      classes
          .map(
            (name) =>
                '''
@Table()
final class $name {
  const $name({required this.id, ${[for (var column = 0; column < 29; column++) 'this.c$column'].join(', ')}});

  final int id;

${[
                  for (var column = 0; column < 29; column++) '  final ${['int', 'String', 'double', 'DateTime', 'bool'][column % 5]}? c$column;',
                ].join('\n')}
}
''',
          )
          .toList()
          .join('\n'),
    );
    final files = {'models.dart': models};
    final stopwatch = Stopwatch()..start();

    // Act
    final first = await fixture.build(scenario: 'wide', files: files);
    final firstTime = stopwatch.elapsedMilliseconds;
    final again = await fixture.build(scenario: 'wide', files: files);
    final againTime = stopwatch.elapsedMilliseconds - firstTime;

    // Assert
    expect(first.error, isNull, reason: '$first');
    expect(first.compileErrors, isEmpty);
    expect(first.recorded, ['v1']);
    expect(again.recorded, isEmpty);
    expect(firstTime, lessThan(30000));
    expect(againTime, lessThan(15000));
  });
}
