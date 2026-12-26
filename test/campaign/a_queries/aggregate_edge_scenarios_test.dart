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
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/keyword.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress/node.dart';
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

  List<int> ids(List<Measure> rows) => rows.map((row) => row.id).toList();

  List<int> seed(List<MeasureDraft> drafts) => ids(stress.measures.all.insert(drafts).orThrow());

  group('aggregates of an empty table', () {
    test('sum is 0, avg, min and max are null, and count is 0', () {
      // Act
      final sum = stress.measures.all.sum<int>((o) => o.score);
      final sumOfDoubles = stress.measures.all.sum<double>((o) => o.ratio);
      final avg = stress.measures.all.avg((o) => o.score);
      final min = stress.measures.all.min((o) => o.at);
      final max = stress.measures.all.max((o) => o.label);
      final count = stress.measures.all.count();

      // Assert
      expect(sum, 0);
      expect(sumOfDoubles, 0.0);
      expect(avg, isNull);
      expect(min, isNull);
      expect(max, isNull);
      expect(count, 0);
    });

    test('a column holding only nulls aggregates as an empty one', () {
      // Arrange
      seed(const [MeasureDraft(), MeasureDraft()]);

      // Act
      final sum = stress.measures.all.sum<int>((o) => o.count);
      final avg = stress.measures.all.avg((o) => o.ratio);
      final min = stress.measures.all.min((o) => o.span);

      // Assert
      expect(sum, 0);
      expect(avg, isNull);
      expect(min, isNull);
    });

    test('a group and a projection of an empty table read no row', () {
      // Act
      final groups = stress.measures.groupBy((o) => o.level).count().get();
      final values = stress.measures.all.select((o) => o.label).get();
      final first = stress.measures.all.select((o) => o.label).first();

      // Assert
      expect(groups, isEmpty);
      expect(values, isEmpty);
      expect(first, isNull);
    });
  });

  group('sums', () {
    test('the sum of an int column is exact past 2^53', () {
      // Arrange
      seed(const [MeasureDraft(score: 9007199254740992), MeasureDraft(score: 1), MeasureDraft(score: 1)]);

      // Act
      final sum = stress.measures.all.sum<int>((o) => o.score);
      final grouped = stress.measures.groupBy((o) => o.rank).sum((o) => o.score).get();

      // Assert
      expect(sum, 9007199254740994);
      expect(grouped.single.value, 9007199254740994);
    });

    test('the sum of an int column reads as an int whatever the type it is '
        'given to', () {
      // Arrange
      seed(const [MeasureDraft(score: 2), MeasureDraft(score: 3)]);

      // Act
      final Object total = stress.measures.all.sum((o) => o.score);
      final number = stress.measures.all.sum<num>((o) => o.score);

      // Assert
      expect(total, isA<int>());
      expect(number, isA<int>());
      expect('$total', '5');
    });

    test('a sum past the largest int throws a typed error rather than '
        'answer a wrong number', () {
      // Arrange
      seed(const [MeasureDraft(score: 9223372036854775807), MeasureDraft(score: 1)]);

      // Act
      int sum() => stress.measures.all.sum((o) => o.score);
      List<Group<int, int>> grouped() => stress.measures.groupBy((o) => o.rank).sum((o) => o.score).get();

      // Assert
      expect(sum, throwsA(isA<DatabaseSumOverflowError>().having((error) => error.table, 'table', 'stress_measures')));
      expect(grouped, throwsA(isA<DatabaseSumOverflowError>()));
    });

    test('the sum of a double column adds the doubles, an infinity '
        'included', () {
      // Arrange
      seed(const [MeasureDraft(ratio: 0.5), MeasureDraft(ratio: 0.25), MeasureDraft()]);

      // Act
      final sum = stress.measures.all.sum<double>((o) => o.ratio);
      stress.measures.insert(const MeasureDraft(ratio: double.infinity));
      final infinite = stress.measures.all.sum<double>((o) => o.ratio);

      // Assert
      expect(sum, 0.75);
      expect(infinite, double.infinity);
    });

    test('the sum of a group whose numbers are all null is 0, and a having '
        'compares it as 0', () {
      // Arrange
      seed(const [MeasureDraft(rank: 1), MeasureDraft(rank: 2, count: 4)]);

      // Act
      final groups = stress.measures.groupBy((o) => o.rank).sum((o) => o.count).orderByKey().get();
      final zero = stress.measures.groupBy((o) => o.rank).sum((o) => o.count).having((v) => v.eq(0)).get();

      // Assert
      expect(groups, const [Group<int, int>(key: 1, value: 0), Group<int, int>(key: 2, value: 4)]);
      expect(zero, const [Group<int, int>(key: 1, value: 0)]);
    });
  });

  group('groups', () {
    test('the rows whose key is null form one group of their own, first in '
        'the order of the keys', () {
      // Arrange
      seed(const [
        MeasureDraft(level: Priority.high),
        MeasureDraft(),
        MeasureDraft(level: Priority.high),
        MeasureDraft(),
        MeasureDraft(level: Priority.low),
      ]);

      // Act
      final ascending = stress.measures.groupBy((o) => o.level).count().orderByKey().get();
      final descending = stress.measures.groupBy((o) => o.level).count().orderByKey(SortOrder.descending).get();

      // Assert
      expect(ascending, const [
        Group<Priority?, int>(key: null, value: 2),
        Group<Priority?, int>(key: Priority.high, value: 2),
        Group<Priority?, int>(key: Priority.low, value: 1),
      ]);
      expect(descending.last.key, isNull);
    });

    test('min and max of a group skip its nulls and are null when it holds '
        'only nulls', () {
      // Arrange
      final at = DateTime.utc(1950);
      seed([MeasureDraft(rank: 1, at: at), const MeasureDraft(rank: 1), const MeasureDraft(rank: 2)]);

      // Act
      final min = stress.measures.groupBy((o) => o.rank).min((o) => o.at).orderByKey().get();

      // Assert
      expect(min, [Group<int, DateTime?>(key: 1, value: at), const Group<int, DateTime?>(key: 2, value: null)]);
    });

    test('a having with several conditions keeps the groups that meet all '
        'of them, and orderByValue with a limit keeps the top ones', () {
      // Arrange
      seed([for (var index = 0; index < 10; index++) MeasureDraft(rank: index % 4, score: index)]);

      // Act
      final narrowed = stress.measures
          .groupBy((o) => o.rank)
          .count()
          .having((n) => n.gte(2))
          .having((n) => n.lt(3))
          .orderByKey()
          .get();
      final top = stress.measures
          .groupBy((o) => o.rank)
          .sum((o) => o.score)
          .orderByValue(SortOrder.descending)
          .limit(2)
          .get();
      final none = stress.measures.groupBy((o) => o.rank).count().limit(0).get();

      // Assert
      expect(narrowed.map((group) => group.key), [2, 3]);
      expect(top, const [Group<int, int>(key: 1, value: 15), Group<int, int>(key: 0, value: 12)]);
      expect(none, isEmpty);
    });

    test('a group of a limited query groups only the rows within the '
        'limit', () {
      // Arrange
      seed([for (var index = 0; index < 6; index++) MeasureDraft(rank: index)]);

      // Act
      final groups = stress.measures.order(column: (o) => o.rank).limit(3).groupBy((o) => o.rank).count().get();
      final sum = stress.measures.order(column: (o) => o.rank, isDescending: true).limit(2).sum((o) => o.rank);

      // Assert
      expect(groups.map((group) => group.key), [0, 1, 2]);
      expect(sum, 9);
    });
  });

  group('projections', () {
    test('select2 and select3 read nulls and every kind as stored', () {
      // Arrange
      final at = DateTime.utc(1969, 7, 20, 20, 17);
      seed([MeasureDraft(label: 'a', at: at, level: Priority.low), const MeasureDraft()]);

      // Act
      final pairs = stress.measures
          .order(column: (o) => o.id)
          .select2(first: (o) => o.label, second: (o) => o.at)
          .get();
      final triples = stress.measures
          .order(column: (o) => o.id)
          .select3(first: (o) => o.level, second: (o) => o.span, third: (o) => o.score)
          .get();

      // Assert
      expect(pairs.first.first, 'a');
      expect(pairs.first.second, at);
      expect(pairs.last.first, isNull);
      expect(pairs.last.second, isNull);
      expect(triples.first.first, Priority.low);
      expect(triples.last.second, isNull);
      expect(triples.last.third, 0);
    });
  });

  group('pages', () {
    test('a last page exactly full has no next page', () {
      // Arrange
      seed([for (var index = 0; index < 4; index++) const MeasureDraft()]);

      // Act
      final first = stress.measures.page(const TablePageRequest(size: 2));
      final second = stress.measures.page(first.next!);

      // Assert
      expect(first.items, hasLength(2));
      expect(second.items, hasLength(2));
      expect(second.next, isNull);
    });

    test('a page of size one walks the rows one by one, and a page of the '
        'largest int reads them all at once', () {
      // Arrange
      final written = seed([for (var i = 0; i < 3; i++) const MeasureDraft()]);

      // Act
      final walked = <int>[];
      TablePageRequest? request = const TablePageRequest(size: 1);
      while (request != null) {
        final page = stress.measures.page(request);
        walked.addAll(ids(page.items));
        request = page.next;
      }
      final all = stress.measures.page(const TablePageRequest(size: 9223372036854775807));

      // Assert
      expect(walked, written);
      expect(ids(all.items), written);
      expect(all.next, isNull);
    });

    test('a page of an empty table and of a filter that matches nothing is '
        'empty, without a next page', () {
      // Act
      final empty = stress.measures.page(const TablePageRequest());
      seed(const [MeasureDraft()]);
      final none = stress.measures.where((o) => o.score.gt(0)).page(const TablePageRequest());

      // Assert
      expect(empty.items, isEmpty);
      expect(empty.next, isNull);
      expect(none.items, isEmpty);
      expect(none.next, isNull);
    });

    test('a table whose key is an int pages in the order of its keys, and '
        'one with another key in the order of the inserts, a save '
        'keeping the place of its row', () {
      // Arrange
      stress.select.all.insert(const [
        Keyword(order: 5, group: 'a'),
        Keyword(order: 1, group: 'b'),
        Keyword(order: 3, group: 'c'),
      ]).orThrow();
      stress.nodes.all.insert(const [Node(id: 'z'), Node(id: 'a'), Node(id: 'm')]).orThrow();
      stress.nodes.save(const Node(id: 'z', slug: 'moved?')).orThrow();

      // Act
      final keywords = stress.select.page(const TablePageRequest()).items;
      final nodes = stress.nodes.page(const TablePageRequest()).items;

      // Assert
      expect(keywords.map((row) => row.order).toList(), [1, 3, 5]);
      expect(nodes.map((row) => row.id).toList(), ['z', 'a', 'm']);
    });

    test('a page after the last row of the table is empty', () {
      // Arrange
      seed(const [MeasureDraft(), MeasureDraft()]);
      final first = stress.measures.page(const TablePageRequest(size: 1));

      // Act
      stress.measures.where((o) => o.id.gt(first.items.single.id)).delete();
      final after = stress.measures.page(first.next!);

      // Assert
      expect(after.items, isEmpty);
      expect(after.next, isNull);
    });
  });
}
