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
import '../../support/tables/stress/keyword.dart';
import '../../support/tables/stress/leaf.dart';
import '../../support/tables/stress/measure.dart';
import '../../support/tables/stress/node.dart';
import '../../support/tables/stress/ticket.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/tables/values/bytes.dart';
import '../../support/tables/values/code.dart';
import '../../support/tables/values/flag.dart';
import '../../support/tables/values/level.dart';
import '../../support/tables/values/priority.dart';
import '../../support/tables/values/ratio.dart';
import '../../support/tables/values/span.dart';
import '../../support/tables/values/stamp.dart';

void main() {
  late LeaseTracker leases;
  late StressTables stress;

  setUp(() async {
    leases = LeaseTracker();
    stress = await initializeStress(leases: leases);
  });

  tearDown(() => leases.release());

  Measure insert(MeasureDraft draft) => stress.measures.insert(draft).orThrow();

  group('updates', () {
    test('a column set to null, and an addition to a null that stays '
        'null', () {
      // Arrange
      final row = insert(const MeasureDraft(count: 1, label: 'a'));
      final none = insert(const MeasureDraft());

      // Act
      final cleared = stress.measures.where((o) => o.id.eq(row.id)).update((o) => o.label(null)..count(null));
      final added = stress.measures
          .where((o) => o.id.eq(none.id))
          .update((o) => o.incrementCount(5)..incrementScore(2));

      // Assert
      expect(cleared, isA<Written<int>>());
      expect(added.orThrow(), 1);
      final read = stress.measures.key(row.id).get()!;
      expect(read.label, isNull);
      expect(read.count, isNull);
      final grown = stress.measures.key(none.id).get()!;
      expect(grown.count, isNull);
      expect(grown.score, 2);
    });

    test('a value set then added to is that value plus the addition, as '
        'the cascade reads', () {
      // Arrange
      final row = insert(const MeasureDraft(score: 100, count: 1));
      final query = stress.measures.where((o) => o.id.eq(row.id));

      // Act
      query.update(
        (o) => o.score(5)
          ..incrementScore(1)
          ..incrementScore(2),
      );
      final afterSet = stress.measures.key(row.id).get()!.score;
      query.update((o) => o.incrementScore(10)..score(7));
      final afterAdd = stress.measures.key(row.id).get()!.score;
      query.update((o) => o.count(null)..incrementCount(3));
      final nullPlus = stress.measures.key(row.id).get()!.count;

      // Assert
      expect(afterSet, 8);
      expect(afterAdd, 7);
      expect(nullPlus, isNull);
    });

    test('an addition past the largest int is rejected, not wrapped', () {
      // Arrange
      final row = insert(const MeasureDraft(score: 9223372036854775807));

      // Act
      final result = stress.measures.where((o) => o.id.eq(row.id)).update((o) => o.incrementScore(1));

      // Assert
      expect(result, isA<Rejected<int>>());
      expect(stress.measures.key(row.id).get()!.score, 9223372036854775807);
    });

    test('an update, a save and a delete of a missing key', () {
      // Arrange
      const missing = Measure(id: 404, count: 1);

      // Act
      final updated = stress.measures.update(missing);
      final deleted = stress.measures.key(missing.id).delete();
      final upserted = stress.measures.save(missing);
      final again = stress.measures.save(const Measure(id: 404, count: 2));

      // Assert
      expect(updated, isA<Rejected<int>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.missing));
      expect(deleted.orThrow(), 0);
      expect(upserted.orThrow().count, 1);
      expect(again.orThrow().count, 2);
      expect(stress.measures.all.count(), 1);
    });

    test('keys().delete counts each row once when a key is given twice', () {
      // Arrange
      final a = insert(const MeasureDraft());
      final b = insert(const MeasureDraft());

      // Act
      final deleted = stress.measures.keys([a.id, a.id, b.id, 999]).delete();

      // Assert
      expect(deleted.orThrow(), 2);
      expect(stress.measures.all.count(), 0);
    });

    test('keys().delete takes forty thousand keys', () {
      // Arrange
      final rows = stress.measures.all.insert([
        for (var index = 0; index < 40000; index++) const MeasureDraft(),
      ]).orThrow();

      // Act
      final deleted = stress.measures.keys(rows.skip(1).map((row) => row.id).toList()).delete();

      // Assert
      expect(deleted.orThrow(), 39999);
      expect(stress.measures.all.count(), 1);
    });

    test('all.insert and all.save of nothing write nothing', () {
      // Arrange
      const drafts = <MeasureDraft>[];

      // Act
      final inserted = stress.measures.all.insert(drafts);
      final upserted = stress.measures.all.save(const []);
      final deleted = stress.measures.keys(const []).delete();

      // Assert
      expect(inserted.orThrow(), isEmpty);
      expect(upserted.orThrow(), isEmpty);
      expect(deleted.orThrow(), 0);
    });
  });

  group('the rules of the tables', () {
    test('a key the app gives twice is rejected as a primary key', () {
      // Arrange
      stress.nodes.insert(const Node(id: 'root'));

      // Act
      final result = stress.nodes.insert(const Node(id: 'root'));

      // Assert
      expect(result, isA<Rejected<Node>>());
      expect((result as Rejected<Node>).conflict, WriteConflict.primaryKey);
      expect(result.table, 'stress_nodes');
    });

    test('a unique value taken twice is rejected, and null is never '
        'taken', () {
      // Arrange
      stress.nodes
        ..insert(const Node(id: 'a', slug: 'home'))
        ..insert(const Node(id: 'b'));

      // Act
      final taken = stress.nodes.insert(const Node(id: 'c', slug: 'home'));
      final secondNull = stress.nodes.insert(const Node(id: 'd'));

      // Assert
      expect((taken as Rejected<Node>).conflict, WriteConflict.unique);
      expect(secondNull, isA<Written<Node>>());
    });

    test('a reference to no row is rejected as a foreign key', () {
      // Arrange
      const orphan = LeafDraft(nodeId: 'nowhere');

      // Act
      final result = stress.leafs.insert(orphan);

      // Assert
      expect((result as Rejected<Leaf>).conflict, WriteConflict.foreignKey);
    });

    test('a deleted parent deletes its children, sets null in what hung on '
        'it, and is refused while a row restricts it', () {
      // Arrange
      stress.nodes
        ..insert(const Node(id: 'root'))
        ..insert(const Node(id: 'child', parentId: 'root'))
        ..insert(const Node(id: 'grandchild', parentId: 'child'))
        ..insert(const Node(id: 'holder'));
      final hung = stress.leafs.insert(const LeafDraft(nodeId: 'grandchild')).orThrow();
      stress.leafs.insert(const LeafDraft(heldBy: 'holder'));

      // Act
      final deleted = stress.nodes.where((o) => o.id.eq('root')).delete();
      final restricted = stress.nodes.where((o) => o.id.eq('holder')).delete();

      // Assert
      expect(deleted.orThrow(), 1);
      expect(stress.nodes.all.count(), 1);
      expect(stress.leafs.key(hung.id).get()!.nodeId, isNull);
      expect((restricted as Rejected<int>).conflict, WriteConflict.foreignKey);
      expect(stress.nodes.key('holder').get(), isNotNull);
    });

    test('a NaN is null to SQLite: rejected where null is not allowed, '
        'and read back null where it is', () {
      // Arrange
      const nan = MeasureDraft(total: double.nan, ratio: double.nan);

      // Act
      final rejected = stress.measures.insert(nan);
      final kept = stress.measures.insert(const MeasureDraft(ratio: double.nan));

      // Assert
      expect((rejected as Rejected<Measure>).conflict, WriteConflict.notNull);
      expect(kept.orThrow().ratio, isNull);
    });

    test('orThrow on a rejected write throws its typed error', () {
      // Arrange
      final result = stress.leafs.insert(const LeafDraft(nodeId: 'nowhere'));

      // Act
      void read() => result.orThrow();

      // Assert
      expect(
        read,
        throwsA(
          isA<DatabaseWriteRejectedError>().having((error) => error.conflict, 'conflict', WriteConflict.foreignKey),
        ),
      );
      expect(result.map((leaf) => leaf.id), isA<Rejected<int>>());
      expect(result.valueOrNull, isNull);
    });
  });

  group('values', () {
    test('a date keeps its microsecond, before 1970 and at the limits of '
        'DateTime', () {
      // Arrange
      final dates = [
        DateTime.utc(1969, 12, 31, 23, 59, 59, 999, 999),
        DateTime.utc(1),
        DateTime.fromMicrosecondsSinceEpoch(-8640000000000000000, isUtc: true),
        DateTime.fromMicrosecondsSinceEpoch(8640000000000000000, isUtc: true),
        DateTime(2024, 3, 31, 2, 30, 0, 0, 7),
      ];

      // Act
      final rows = dates.map((date) => insert(MeasureDraft(at: date))).toList();

      // Assert
      for (var index = 0; index < dates.length; index++) {
        final read = stress.measures.key(rows[index].id).get()!.at!;
        expect(read.isUtc, isTrue);
        expect(read.isAtSameMomentAs(dates[index]), isTrue);
        expect(read.microsecondsSinceEpoch, dates[index].microsecondsSinceEpoch);
      }
    });

    test('a negative duration and an empty blob come back, a negative zero '
        'comes back positive', () {
      // Arrange
      final draft = MeasureDraft(span: const Duration(days: -400, microseconds: -1), data: Uint8List(0), ratio: -0);

      // Act
      final row = insert(draft);

      // Assert
      final read = stress.measures.key(row.id).get()!;
      expect(read.span, const Duration(days: -400, microseconds: -1));
      expect(read.data, isNotNull);
      expect(read.data, isEmpty);
      expect(draft.ratio!.isNegative, isTrue);
      expect(read.ratio, 0);
      expect(read.ratio!.isNegative, isFalse);
    });

    test('every extension type reads back as written, the one without a '
        'public constructor by a cast', () {
      // Arrange
      final stamp = Stamp(DateTime.utc(2020, 1, 2, 3, 4, 5, 6, 7));
      final draft = WrappedDraft(
        stamp: stamp,
        level: const Level(Priority.high),
        span: const Span(Duration(hours: -2)),
        bytes: Bytes(Uint8List.fromList([1, 2, 3])),
        flag: const Flag(false),
        ratio: const Ratio(double.infinity),
        code: Code.parse('abc'),
      );

      // Act
      final row = stress.wrappeds.insert(draft).orThrow();
      final found = stress.wrappeds.key(row.id).get()!;
      final filtered = stress.wrappeds
          .where(
            (o) => o.code.eq(Code.parse('abc'))
              ..level.eq(const Level(Priority.high))
              ..stamp.lte(stamp)
              ..flag.eq(const Flag(false))
              ..ratio.gt(const Ratio(1)),
          )
          .one();

      // Assert
      expect(found.stamp.value, stamp.value);
      expect(found.level.value, Priority.high);
      expect(found.span, const Span(Duration(hours: -2)));
      expect(found.bytes?.value, [1, 2, 3]);
      expect(found.flag?.isOn, isFalse);
      expect(found.ratio?.value, double.infinity);
      expect(found.code?.value, 'ABC');
      expect(filtered?.id, row.id);
    });

    test('a table and columns named after SQL words are written and read', () {
      // Arrange
      const row = Keyword(order: 1, group: 'g', select: 's');

      // Act
      final inserted = stress.select.insert(row).orThrow();
      stress.select.update(const Keyword(order: 1, group: 'h', index: 3));
      final read = stress.select
          .where(
            (o) => o.group.eq('h')
              ..select.isNull()
              ..index.gt(2),
          )
          .order(column: (o) => o.from)
          .one();

      // Assert
      expect(inserted.from, '');
      expect(read?.order, 1);
      expect(stress.select.name, 'stress_select');
    });

    test('a table holding only its key takes empty drafts', () {
      // Arrange
      const draft = TicketDraft();

      // Act
      final one = stress.tickets.insert(draft).orThrow();
      final many = stress.tickets.all.insert(const [draft, draft]).orThrow();
      final updated = stress.tickets.update(one);
      final upserted = stress.tickets.save(const Ticket(id: 99)).orThrow();

      // Assert
      expect([one.id, for (final ticket in many) ticket.id], [1, 2, 3]);
      expect(updated.orThrow(), 1);
      expect(upserted.id, 99);
      expect(stress.tickets.all.count(), 4);
    });
  });
}
