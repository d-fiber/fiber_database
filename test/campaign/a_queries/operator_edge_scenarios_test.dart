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

import 'dart:math';
import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/tables/values/priority.dart';

void main() {
  const largest = 9223372036854775807;
  const smallest = -9223372036854775808;
  late LeaseTracker leases;
  late StressTables stress;

  setUp(() async {
    leases = LeaseTracker();
    stress = await initializeStress(leases: leases);
  });

  tearDown(() => leases.release());

  List<int> ids(List<Measure> rows) => rows.map((row) => row.id).toList();

  List<int> seed(List<MeasureDraft> drafts) => ids(stress.measures.all.insert(drafts).orThrow());

  List<int> found(Filter<MeasureWhere> filter) => ids(stress.measures.where(filter).order(column: (o) => o.id).get());

  group('integers at their bounds', () {
    test('the largest and the smallest int compare, order and match', () {
      // Arrange
      final [low, zero, high] = seed(const [
        MeasureDraft(score: smallest),
        MeasureDraft(),
        MeasureDraft(score: largest),
      ]);

      // Act
      final results = [
        found((o) => o.score.eq(largest)),
        found((o) => o.score.eq(smallest)),
        found((o) => o.score.gt(largest - 1)),
        found((o) => o.score.lt(smallest + 1)),
        found((o) => o.score.between(low: smallest, high: largest)),
        found((o) => o.score.isIn(const [smallest, largest])),
        ids(stress.measures.order(column: (o) => o.score).get()),
      ];

      // Assert
      expect(results, [
        [high],
        [low],
        [high],
        [low],
        [low, zero, high],
        [low, high],
        [low, zero, high],
      ]);
    });

    test('the bounds of int and the integers past 2^53 keep every digit in '
        'an isIn of more than a hundred values', () {
      // Arrange
      const past = 9007199254740992 + 1;
      final [low, high, odd, _] = seed(const [
        MeasureDraft(score: smallest),
        MeasureDraft(score: largest),
        MeasureDraft(score: past),
        MeasureDraft(score: past - 1),
      ]);
      final values = [for (var index = 0; index < 200; index++) index + 10, smallest, largest, past];

      // Act
      final rows = found((o) => o.score.isIn(values));

      // Assert
      expect(rows, [low, high, odd]);
    });
  });

  group('doubles', () {
    test('the infinities compare and order around every finite number', () {
      // Arrange
      final [negative, small, positive] = seed(const [
        MeasureDraft(total: double.negativeInfinity),
        MeasureDraft(total: double.minPositive),
        MeasureDraft(total: double.infinity),
      ]);

      // Act
      final results = [
        found((o) => o.total.eq(double.infinity)),
        found((o) => o.total.lt(-double.maxFinite)),
        found((o) => o.total.gt(double.maxFinite)),
        found((o) => o.total.between(low: double.negativeInfinity, high: double.infinity)),
        ids(stress.measures.order(column: (o) => o.total).get()),
      ];

      // Assert
      expect(results, [
        [positive],
        [negative],
        [positive],
        [negative, small, positive],
        [negative, small, positive],
      ]);
    });

    test('an isIn of more than a hundred doubles finds an infinity, as one '
        'of a few values does', () {
      // Arrange
      final [infinite, _, negative] = seed(const [
        MeasureDraft(total: double.infinity),
        MeasureDraft(total: 3.5),
        MeasureDraft(total: double.negativeInfinity),
      ]);
      final many = [for (var index = 0; index < 150; index++) index + 0.25, double.infinity, double.negativeInfinity];

      // Act
      final few = found((o) => o.total.isIn(const [double.infinity, double.negativeInfinity]));
      final more = found((o) => o.total.isIn(many));

      // Assert
      expect(few, [infinite, negative]);
      expect(more, [infinite, negative]);
    });

    test('an isIn of forty thousand doubles with an infinity in it does not '
        'reach the limit of SQLite on its parameters', () {
      // Arrange
      final [infinite, _] = seed(const [MeasureDraft(total: double.infinity), MeasureDraft(total: 3.5)]);
      final values = [for (var index = 0; index < 40000; index++) index + 0.25, double.infinity];

      // Act
      final rows = found((o) => o.total.isIn(values));

      // Assert
      expect(rows, [infinite]);
    });

    test('an isIn of two thousand doubles of every magnitude finds each of '
        'them, every bit kept through the JSON array', () {
      // Arrange
      final random = Random(7);
      final values = [
        for (var index = 0; index < 2000; index++) (random.nextDouble() - 0.5) * pow(10, random.nextInt(600) - 300),
        double.minPositive,
        double.maxFinite,
        0.1,
        1 / 3,
        2.2250738585072014e-308,
      ];
      seed(values.map((value) => MeasureDraft(total: value)).toList());

      // Act
      final count = stress.measures.where((o) => o.total.isIn(values)).count();

      // Assert
      expect(count, values.length);
    });

    test('a NaN is null in a condition, as it is when stored', () {
      // Arrange
      final [one, nan, none] = seed(const [MeasureDraft(ratio: 1), MeasureDraft(ratio: double.nan), MeasureDraft()]);

      // Act
      final results = [
        found((o) => o.ratio.eq(double.nan)),
        found((o) => o.ratio.neq(double.nan)),
        found((o) => o.ratio.isIn(const [double.nan])),
        found((o) => o.ratio.gt(double.nan)),
        found((o) => o.ratio.between(low: double.nan, high: 2)),
        found((o) => o.total.eq(double.nan)),
        found((o) => o.total.neq(double.nan)),
      ];

      // Assert
      expect(results, [
        [nan, none],
        [one],
        [nan, none],
        <int>[],
        <int>[],
        <int>[],
        [one, nan, none],
      ]);
    });

    test('a NaN among more than a hundred values matches no row by itself', () {
      // Arrange
      final [half, _] = seed(const [MeasureDraft(total: 0.5), MeasureDraft(total: 7)]);
      final values = [for (var index = 0; index < 150; index++) index + 0.5, double.nan];

      // Act
      final total = found((o) => o.total.isIn(values));
      final ratio = found((o) => o.ratio.isIn(values));

      // Assert
      expect(total, [half]);
      expect(ratio, [half, 2], reason: 'the NaN of a nullable column is null');
    });

    test('zero and negative zero are the same value', () {
      // Arrange
      const minusZero = 1 / double.negativeInfinity;
      final [zero, negative] = seed(const [MeasureDraft(), MeasureDraft(total: minusZero)]);

      // Act
      final positive = found((o) => o.total.eq(0));
      final negativeZero = found((o) => o.total.eq(minusZero));
      final greater = found((o) => o.total.gt(minusZero));

      // Assert
      expect(positive, [zero, negative]);
      expect(negativeZero, [zero, negative]);
      expect(greater, isEmpty);
    });
  });

  group('dates and durations', () {
    test('a date before 1970, one after 2038 and the microseconds compare '
        'and order as in Dart', () {
      // Arrange
      final ancient = DateTime.utc(1);
      final before = DateTime.utc(1969, 12, 31, 23, 59, 59, 999, 999);
      final epoch = DateTime.utc(1970);
      final after = DateTime.utc(2038, 1, 19, 3, 14, 8);
      final far = DateTime.utc(275759);
      final [a, b, c, d, e] = seed([
        MeasureDraft(at: far),
        MeasureDraft(at: before),
        MeasureDraft(at: epoch),
        MeasureDraft(at: ancient),
        MeasureDraft(at: after),
      ]);

      // Act
      final order = ids(stress.measures.order(column: (o) => o.at).get());
      final beforeEpoch = found((o) => o.at.lt(epoch));
      final oneMicrosecond = found(
        (o) => o.at.between(low: before, high: epoch.subtract(const Duration(microseconds: 1))),
      );
      final pastY2038 = found((o) => o.at.gt(DateTime.utc(2038)));
      final read = stress.measures.key(b).get()!.at;

      // Assert
      expect(order, [d, b, c, e, a]);
      expect(beforeEpoch, [b, d]);
      expect(oneMicrosecond, [b]);
      expect(pastY2038, [a, e]);
      expect(read, before);
    });

    test('a local date finds the same instant stored in UTC, and orders by '
        'instant rather than by wall clock', () {
      // Arrange
      final utc = DateTime.utc(2024, 6, 1, 12);
      final [stored] = seed([MeasureDraft(at: utc)]);

      // Act
      final byLocal = found((o) => o.at.eq(utc.toLocal()));
      final byOffset = found((o) => o.at.gt(DateTime.parse('2024-06-01T13:00:00+02:00')));

      // Assert
      expect(byLocal, [stored]);
      expect(byOffset, [stored], reason: '13:00+02:00 is 11:00 UTC');
    });

    test('a negative duration compares below zero, and the microseconds '
        'count', () {
      // Arrange
      final [negative, zero, tiny] = seed(const [
        MeasureDraft(span: Duration(days: -3)),
        MeasureDraft(span: Duration.zero),
        MeasureDraft(span: Duration(microseconds: 1)),
      ]);

      // Act
      final below = found((o) => o.span.lt(Duration.zero));
      final above = found((o) => o.span.gt(Duration.zero));
      final order = ids(stress.measures.order(column: (o) => o.span, isDescending: true).get());
      final min = stress.measures.all.min((o) => o.span);

      // Assert
      expect(below, [negative]);
      expect(above, [tiny]);
      expect(order, [tiny, zero, negative]);
      expect(min, const Duration(days: -3));
    });
  });

  group('every kind in an isIn of 0, 1, 100, 101 and 10 000 values', () {
    test('each size finds the same rows, the JSON array included', () {
      // Arrange
      final at = DateTime.utc(1960, 5, 5, 0, 0, 0, 0, 7);
      final bytes = Uint8List.fromList([0, 1, 254, 255]);
      final [hit, _] = seed([
        MeasureDraft(
          count: -5,
          label: 'é 😀',
          flag: false,
          level: Priority.normal,
          at: at,
          span: const Duration(microseconds: -9),
          data: bytes,
        ),
        const MeasureDraft(count: 1, label: 'x', flag: true),
      ]);

      // Act
      final results = <String, List<int>>{};
      for (final size in [0, 1, 100, 101, 10000]) {
        final filler = size == 0 ? 0 : size - 1;
        List<T> values<T>({required T hit, required T Function(int) other}) =>
            size == 0 ? <T>[] : [for (var i = 0; i < filler; i++) other(i), hit];
        results['$size'] = found(
          (o) => o
            ..count.isIn(values(hit: -5, other: (i) => 1000 + i))
            ..label.isIn(values(hit: 'é 😀', other: (i) => 'é $i'))
            ..level.isIn(values(hit: Priority.normal, other: (_) => Priority.high))
            ..at.isIn(
              values(
                hit: at,
                other: (i) => at.add(Duration(microseconds: i + 1)),
              ),
            )
            ..span.isIn(
              values(
                hit: const Duration(microseconds: -9),
                other: (i) => Duration(microseconds: i),
              ),
            )
            ..data.isIn(values(hit: bytes, other: (i) => Uint8List.fromList([i % 256, i ~/ 256]))),
        );
      }

      // Assert
      expect(results, {
        '0': <int>[],
        '1': [hit],
        '100': [hit],
        '101': [hit],
        '10000': [hit],
      });
    });

    test('a bool takes an isIn of more than a hundred values', () {
      // Arrange
      final [no, yes, _] = seed(const [MeasureDraft(flag: false), MeasureDraft(flag: true), MeasureDraft()]);

      // Act
      final both = found((o) => o.flag.isIn([for (var i = 0; i < 150; i++) i.isEven]));
      final withNull = found((o) => o.flag.isIn([for (var i = 0; i < 150; i++) true, null]));

      // Assert
      expect(both, [no, yes]);
      expect(withNull, [yes, 3]);
    });
  });

  group('texts', () {
    test('like keeps the backslash as a plain character, and its own % and '
        '_ as wildcards', () {
      // Arrange
      final [path, other, percent] = seed(const [
        MeasureDraft(label: r'C:\Temp'),
        MeasureDraft(label: 'C:/Temp'),
        MeasureDraft(label: '100%'),
      ]);

      // Act
      final backslash = found((o) => o.label.like(r'c:\temp'));
      final anyOne = found((o) => o.label.like('c:_temp'));
      final wildcard = found((o) => o.label.like('100%'));

      // Assert
      expect(backslash, [path]);
      expect(anyOne, [path, other]);
      expect(wildcard, [percent]);
    });

    test('startsWith, endsWith and contains read the characters, not the '
        'UTF-16 units: an emoji, a flag and a combining accent', () {
      // Arrange
      final [emoji, flag, combining] = seed(const [
        MeasureDraft(label: '😀 smile 😀'),
        MeasureDraft(label: '🇫🇷 France'),
        MeasureDraft(label: 'cafe\u0301'),
      ]);

      // Act
      final results = [
        found((o) => o.label.startsWith('😀')),
        found((o) => o.label.endsWith('e 😀')),
        found((o) => o.label.startsWith('🇫')),
        found((o) => o.label.endsWith('\u0301')),
        found((o) => o.label.endsWith('é')),
        found((o) => o.label.contains('😀 s')),
      ];

      // Assert
      expect(results, [
        [emoji],
        [emoji],
        [flag],
        [combining],
        <int>[],
        [emoji],
      ]);
    });

    test('eq and the matches keep the case of every letter, the dotless '
        'and the dotted i of Turkish included', () {
      // Arrange
      final [dotless, dotted, lower] = seed(const [
        MeasureDraft(label: 'ılık'),
        MeasureDraft(label: 'İzmir'),
        MeasureDraft(label: 'izmir'),
      ]);

      // Act
      final results = [
        found((o) => o.label.eq('izmir')),
        found((o) => o.label.startsWith('İ')),
        found((o) => o.label.containsIgnoringCase('IZMIR')),
        found((o) => o.label.like('ILIK')),
        found((o) => o.label.like('_l_k')),
      ];

      // Assert
      expect(results, [
        [lower],
        [dotted],
        [lower],
        <int>[],
        [dotless],
      ]);
    });

    test('a text of a million characters is stored, matched and read back', () {
      // Arrange
      final long = '${'a' * 999999}😀';
      final [row] = seed([MeasureDraft(label: long)]);

      // Act
      final ends = found((o) => o.label.endsWith('a😀'));
      final equal = found((o) => o.label.eq(long));
      final read = stress.measures.key(row).get()!.label;

      // Assert
      expect(ends, [row]);
      expect(equal, [row]);
      expect(read, long);
    });

    test('an order of texts follows their code points, so a character past '
        'U+FFFF sorts after U+FFFF where String.compareTo puts it before', () {
      // Arrange
      final [high, emoji] = seed(const [MeasureDraft(label: '\uffff'), MeasureDraft(label: '😀')]);

      // Act
      final order = ids(stress.measures.order(column: (o) => o.label).get());
      final dart = ['😀', '\uffff']..sort();

      // Assert
      expect(order, [high, emoji]);
      expect(dart, ['😀', '\uffff']);
    });
  });
}
