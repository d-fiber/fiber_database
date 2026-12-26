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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/tables/values/priority.dart';

void main() {
  late LeaseTracker leases;
  late StressTables stress;

  setUp(() async {
    leases = LeaseTracker();
    stress = await initializeStress(leases: leases);
  });

  tearDown(() => leases.release());

  List<int> ids(List<Measure> rows) => [for (final row in rows) row.id];

  List<int> seed(List<MeasureDraft> drafts) => ids(stress.measures.all.insert(drafts).orThrow());

  group('three-valued logic', () {
    test('neq keeps the rows that hold null, as != does in Dart', () {
      // Arrange
      final [one, _, none] = seed(const [MeasureDraft(count: 1), MeasureDraft(count: 2), MeasureDraft()]);

      // Act
      final rows = stress.measures.where((o) => o.count.neq(2)).get();

      // Assert
      expect(ids(rows), [one, none]);
    });

    test('neq and not of eq keep the same rows', () {
      // Arrange
      seed(const [MeasureDraft(label: 'a'), MeasureDraft(label: 'b'), MeasureDraft()]);

      // Act
      final neq = stress.measures.where((o) => o.label.neq('a')).get();
      final not = stress.measures.where((o) => o.not((o) => o.label.eq('a'))).get();

      // Assert
      expect(ids(neq), ids(not));
      expect(neq, hasLength(2));
    });

    test('isIn with a null finds the nulls, and not of it keeps the '
        'others', () {
      // Arrange
      final [one, two, none] = seed(const [MeasureDraft(count: 1), MeasureDraft(count: 2), MeasureDraft()]);

      // Act
      final found = stress.measures.where((o) => o.count.isIn(const [1, null])).get();
      final others = stress.measures.where((o) => o.not((o) => o.count.isIn(const [1, null]))).get();
      final notOne = stress.measures.where((o) => o.not((o) => o.count.isIn(const [1]))).get();

      // Assert
      expect(ids(found), [one, none]);
      expect(ids(others), [two]);
      expect(ids(notOne), [two, none]);
    });

    test('an order with null matches nothing, and not of it every row', () {
      // Arrange
      seed(const [MeasureDraft(count: 1), MeasureDraft()]);

      // Act
      final greater = stress.measures.where((o) => o.count.gt(null)).count();
      final between = stress.measures.where((o) => o.count.between(low: null, high: 5)).count();
      final notGreater = stress.measures.where((o) => o.not((o) => o.count.gt(null))).count();

      // Assert
      expect(greater, 0);
      expect(between, 0);
      expect(notGreater, 2);
    });

    test('an empty isIn matches nothing, and not of it every row', () {
      // Arrange
      seed(const [MeasureDraft(count: 1), MeasureDraft()]);

      // Act
      final none = stress.measures.where((o) => o.count.isIn(const [])).count();
      final all = stress.measures.where((o) => o.not((o) => o.count.isIn(const []))).count();

      // Assert
      expect(none, 0);
      expect(all, 2);
    });
  });

  group('every kind of column', () {
    test('eq finds a bool, an enum, a date, a duration and bytes', () {
      // Arrange
      final at = DateTime.utc(2024, 2, 29, 12, 0, 0, 0, 1);
      final [hit, _] = seed([
        MeasureDraft(
          flag: false,
          level: Priority.high,
          at: at,
          span: const Duration(microseconds: -1),
          data: Uint8List.fromList([0, 255]),
        ),
        const MeasureDraft(flag: true, level: Priority.low),
      ]);

      // Act
      final rows = stress.measures
          .where(
            (o) => o.flag.eq(false)
              ..level.eq(Priority.high)
              ..at.eq(at.toLocal())
              ..span.eq(const Duration(microseconds: -1))
              ..data.eq(Uint8List.fromList([0, 255])),
          )
          .get();

      // Assert
      expect(ids(rows), [hit]);
    });

    test('between with its bounds reversed matches nothing', () {
      // Arrange
      seed(const [MeasureDraft(count: 3)]);

      // Act
      final reversed = stress.measures.where((o) => o.count.between(low: 5, high: 1)).count();
      final inOrder = stress.measures.where((o) => o.count.between(low: 1, high: 5)).count();

      // Assert
      expect(reversed, 0);
      expect(inOrder, 1);
    });

    test('isIn takes ten thousand values, and forty thousand, past the '
        'limit of SQLite on its parameters', () {
      // Arrange
      seed([for (var index = 0; index < 100; index++) MeasureDraft(count: index)]);
      final many = [for (var index = 0; index < 40000; index++) index * 2];

      // Act
      final tenThousand = stress.measures.where((o) => o.count.isIn(many.take(10000))).count();
      final fortyThousand = stress.measures.where((o) => o.count.isIn(many)..score.eq(0)).count();
      final notIn = stress.measures.where((o) => o.not((o) => o.count.isIn(many))).count();

      // Assert
      expect(tenThousand, 50);
      expect(fortyThousand, 50);
      expect(notIn, 50);
    });

    test('forty thousand texts and dates in isIn', () {
      // Arrange
      final at = DateTime.utc(2000);
      seed([MeasureDraft(label: 'it\'s "x"', at: at), const MeasureDraft(label: 'y')]);
      final labels = [for (var index = 0; index < 40000; index++) 'label $index', 'it\'s "x"'];
      final dates = [for (var index = 0; index < 40000; index++) DateTime.utc(1, 1, 1, 0, index), at];

      // Act
      final byLabel = stress.measures.where((o) => o.label.isIn(labels)).count();
      final byDate = stress.measures.where((o) => o.at.isIn(dates)).count();

      // Assert
      expect(byLabel, 1);
      expect(byDate, 1);
    });
  });

  group('texts', () {
    test('the wildcards of LIKE and the backslash are plain characters in '
        'every match', () {
      // Arrange
      final [percent, underscore, backslash, _] = seed(const [
        MeasureDraft(label: '50% off'),
        MeasureDraft(label: 'a_b'),
        MeasureDraft(label: r'c:\temp'),
        MeasureDraft(label: 'abc'),
      ]);

      // Act
      final results = [
        stress.measures.where((o) => o.label.contains('%')).get(),
        stress.measures.where((o) => o.label.startsWith('a_')).get(),
        stress.measures.where((o) => o.label.endsWith(r':\temp')).get(),
        stress.measures.where((o) => o.label.containsIgnoringCase('%')).get(),
        stress.measures.where((o) => o.label.containsIgnoringCase('A_')).get(),
        stress.measures.where((o) => o.label.containsIgnoringCase(r'\T')).get(),
      ];

      // Assert
      expect(
        [for (final rows in results) ids(rows)],
        [
          [percent],
          [underscore],
          [backslash],
          [percent],
          [underscore],
          [backslash],
        ],
      );
    });

    test('containsIgnoringCase folds the ASCII letters only', () {
      // Arrange
      final [ascii, accent, sharp, dotted] = seed(const [
        MeasureDraft(label: 'CAFE'),
        MeasureDraft(label: 'ÉTÉ'),
        MeasureDraft(label: 'STRASSE straße'),
        MeasureDraft(label: 'İstanbul'),
      ]);

      // Act
      final cafe = stress.measures.where((o) => o.label.containsIgnoringCase('cafe')).get();
      final ete = stress.measures.where((o) => o.label.containsIgnoringCase('été')).get();
      final strasse = stress.measures.where((o) => o.label.containsIgnoringCase('STRASSE')).get();
      final istanbul = stress.measures.where((o) => o.label.containsIgnoringCase('istanbul')).get();

      // Assert
      expect(ids(cafe), [ascii]);
      expect(ids(ete), isEmpty, reason: 'É and é differ: $accent');
      expect(ids(strasse), [sharp]);
      expect(ids(istanbul), isEmpty, reason: 'İ is no ASCII I: $dotted');
    });
  });

  group('order and pages', () {
    test('nulls come first in an ascending order and last in a descending '
        'one', () {
      // Arrange
      final [two, none, one] = seed(const [MeasureDraft(count: 2), MeasureDraft(), MeasureDraft(count: 1)]);

      // Act
      final ascending = stress.measures.order(column: (o) => o.count).get();
      final descending = stress.measures.order(column: (o) => o.count, isDescending: true).get();

      // Assert
      expect(ids(ascending), [none, one, two]);
      expect(ids(descending), [two, one, none]);
    });

    test('ties are broken by the next order', () {
      // Arrange
      final drafts = [for (var index = 0; index < 50; index++) MeasureDraft(score: index % 2)];
      final keys = seed(drafts);

      // Act
      final rows = stress.measures.order(column: (o) => o.score).order(column: (o) => o.id, isDescending: true).get();

      // Assert
      expect(ids(rows), [
        for (final key in keys.reversed)
          if ((key - keys.first).isEven) key,
        for (final key in keys.reversed)
          if ((key - keys.first).isOdd) key,
      ]);
    });

    test('a limit of zero reads no row, with first, one and exists too', () {
      // Arrange
      seed(const [MeasureDraft(), MeasureDraft()]);
      final none = stress.measures.all.limit(0);

      // Act
      final rows = none.get();
      final first = none.first();
      final one = none.one();
      final isExisting = none.exists();
      final count = none.count();

      // Assert
      expect(rows, isEmpty);
      expect(first, isNull);
      expect(one, isNull);
      expect(isExisting, isFalse);
      expect(count, 0);
    });

    test('one under a limit of one reads that row', () {
      // Arrange
      final [first, _] = seed(const [MeasureDraft(), MeasureDraft()]);

      // Act
      final row = stress.measures.order(column: (o) => o.id).limit(1).one();

      // Assert
      expect(row?.id, first);
    });

    test('an offset without a limit skips rows, and a negative one is '
        'refused', () {
      // Arrange
      final keys = seed([for (var index = 0; index < 5; index++) const MeasureDraft()]);

      // Act
      final rows = stress.measures.order(column: (o) => o.id).offset(3).get();
      void negative() => stress.measures.all.offset(-1);

      // Assert
      expect(ids(rows), keys.skip(3));
      expect(negative, throwsRangeError);
    });

    test('count, exists, first and one on an empty table', () {
      // Arrange
      final all = stress.measures.all;

      // Act
      final count = all.count();
      final isExisting = all.exists();
      final first = all.first();
      final one = all.one();

      // Assert
      expect(count, 0);
      expect(isExisting, isFalse);
      expect(first, isNull);
      expect(one, isNull);
    });

    test('one throws when two rows match', () {
      // Arrange
      seed(const [MeasureDraft(count: 1), MeasureDraft(count: 1)]);

      // Act
      Measure? read() => stress.measures.where((o) => o.count.eq(1)).one();

      // Assert
      expect(read, throwsA(isA<DatabaseManyRowsError>()));
    });
  });
}
