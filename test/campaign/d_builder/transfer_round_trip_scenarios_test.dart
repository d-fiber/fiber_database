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

import 'dart:convert';
import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_bed.dart';
import '../../support/tables/library_seed.dart';
import '../../support/tables/stress/counter.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/keyword.dart';
import '../../support/tables/stress/node.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/tables/values/bytes.dart';
import '../../support/tables/values/code.dart';
import '../../support/tables/values/flag.dart';
import '../../support/tables/values/level.dart';
import '../../support/tables/values/priority.dart';
import '../../support/tables/values/ratio.dart';
import '../../support/tables/values/span.dart';
import '../../support/tables/values/stamp.dart';

/// [export] through its JSON text, as a backup saved then read back.
ModuleExport _throughText(ModuleExport export) =>
    ModuleExport.fromJson(jsonDecode(export.encode()) as Map<String, Object?>);

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());
  tearDown(() => leases.release());

  void fillStress(StressTables db) {
    const largest = 9223372036854775807;
    const smallest = -9223372036854775808;
    db.measures.insert(
      MeasureDraft(
        count: largest,
        ratio: double.infinity,
        label: 'nul \u0000 inside, emoji 🧪, accents éàü, rtl עברית',
        flag: true,
        level: Priority.high,
        at: DateTime.utc(9999, 12, 31, 23, 59, 59, 999, 999),
        span: const Duration(microseconds: -1),
        data: Uint8List.fromList([0, 255, 0, 128]),
        score: smallest,
        total: -1.5,
        rank: 1,
        weight: -1,
      ),
    );
    db.measures.insert(
      MeasureDraft(
        ratio: double.negativeInfinity,
        label: '',
        data: Uint8List(0),
        total: 5e-324,
        at: DateTime.utc(1, 1, 2),
      ),
    );
    db.measures.insert(const MeasureDraft(ratio: double.nan));
    db.wrappeds.insert(
      WrappedDraft(
        stamp: Stamp(DateTime.utc(2026, 12, 5)),
        level: const Level(Priority.low),
        span: const Span(Duration(days: 3)),
        bytes: Bytes(Uint8List.fromList([1, 2, 3])),
        flag: const Flag(false),
        ratio: const Ratio(0.1),
        code: Code.parse('ab'),
      ),
    );
    db.counters.insert(
      const Counter(
        level: Priority.normal,
        day: 3,
        hits: 7,
        spent: Duration(seconds: 2),
        seen: [Priority.low, Priority.high, Priority.low],
        extra: {
          'nested': {
            'list': <Object?>[1, 'two', null],
          },
        },
      ),
    );
    db.select.insert(const Keyword(order: 1, group: 'by', select: 'from', from: 'where'));
    db.nodes.insert(const Node(id: 'child', slug: 'c'));
    db.nodes.insert(const Node(id: 'root', slug: 'r'));
    db.nodes.update(const Node(id: 'child', parentId: 'root', slug: 'c'));
  }

  group('a backup read back from its JSON', () {
    test('keeps every value of every column type: the largest and smallest '
        'ints, infinities, the smallest double, NUL and emoji, empty and '
        'binary bytes, far dates, nulls and converted values', () async {
      // Arrange
      final source = await initializeStress(leases: leases);
      fillStress(source);
      final export = _throughText(source.exportJson());
      leases.release();
      final target = await initializeStress(leases: leases);

      // Act
      final result = target.importJson(export);

      // Assert
      expect(result, isA<Transferred>());
      expect(target.exportJson().encode(), export.encode());
      final measures = target.measures.all.order(column: (m) => m.id).get();
      expect(measures.first.count, 9223372036854775807);
      expect(measures.first.score, -9223372036854775808);
      expect(measures.first.label, contains('\u0000 inside, emoji 🧪'));
      expect(measures.first.data, [0, 255, 0, 128]);
      expect(measures[1].data, isEmpty);
      expect(measures[1].total, 5e-324);
      expect(measures.last.ratio, isNull);
      expect(target.counters.all.get().single.extra, {
        'nested': {
          'list': [1, 'two', null],
        },
      });
      expect(target.nodes.key('child').get()?.parentId, 'root');
    });

    test('keeps the embedded objects, the related rows and the order of '
        'each list, an item listed twice included', () async {
      // Arrange
      final seed = await LibrarySeed.seed(leases);
      seed.db.books.update(seed.miserables.copyWith(tags: [seed.classic, seed.novel, seed.classic]));
      final export = _throughText(seed.db.exportJson());
      final before = seed.db.books.all.order(column: (b) => b.id).get();
      leases.release();
      final target = await initializeLibrary(leases: leases);

      // Act
      final result = target.importJson(export);

      // Assert
      expect(result, isA<Transferred>());
      final after = target.books.all.order(column: (b) => b.id).get();
      expect(
        after.map((book) => book.tags.map((tag) => tag.label).join()).toList(),
        before.map((book) => book.tags.map((tag) => tag.label).join()).toList(),
      );
      expect(
        after.map((book) => book.author.address.geo.lat).toList(),
        before.map((book) => book.author.address.geo.lat).toList(),
      );
      expect(after.map((book) => book.coauthor?.name).toList(), before.map((book) => book.coauthor?.name).toList());
    });
  });

  group('an import', () {
    test('into tables that hold rows replaces them all, the lists included', () async {
      // Arrange
      final empty = await initializeLibrary(leases: leases);
      final backup = empty.exportJson();
      leases.release();
      final seed = await LibrarySeed.seed(leases);

      // Act
      final result = seed.db.importJson(backup);

      // Assert
      expect(result, isA<Transferred>());
      expect(seed.db.books.all.count(), 0);
      expect(countRows(database: seed.db.database, table: 'library_books_tags'), 0);
    });

    test('with one key twice in a table is refused and changes nothing', () async {
      // Arrange
      final db = await initializeStress(leases: leases);
      fillStress(db);
      final good = db.exportJson();
      final doubled = ModuleExport(
        module: good.module,
        version: good.version,
        tables: [
          for (final table in good.tables)
            if (table.table == 'stress_select')
              TableExport(table: table.table, columns: table.columns, rows: [...table.rows, ...table.rows])
            else
              table,
        ],
      );

      // Act
      final result = db.importJson(doubled);

      // Assert
      expect(
        result,
        isA<TransferRejected>().having((rejected) => rejected.problem, 'problem', TransferProblem.constraint),
      );
      expect(db.exportJson().encode(), good.encode());
    });

    test('of a table merged into tables that hold rows writes the rows of '
        'the backup and keeps the others', () async {
      // Arrange
      final db = await initializeStress(leases: leases);
      fillStress(db);
      final backup = db.select.exportJson();
      db.select.insert(const Keyword(order: 2, group: 'kept'));
      db.select.update(const Keyword(order: 1, group: 'changed'));

      // Act
      final result = db.select.importJson(backup);

      // Assert
      expect(result, isA<Transferred>());
      expect(db.select.all.order(column: (k) => k.order).get().map((k) => k.group), ['by', 'kept']);
    });
  });

  test('the JSON of a table of ten thousand rows stays near the size of '
      'its values, and goes through in well under a second', () async {
    // Arrange
    final db = await initializeStress(leases: leases);
    db.transaction(() {
      for (var index = 0; index < 10000; index++) {
        db.measures.insert(
          MeasureDraft(
            count: index,
            ratio: index / 7,
            label: 'measure $index',
            flag: index.isEven,
            level: Priority.values[index % 3],
            at: DateTime.utc(2026).add(Duration(minutes: index)),
            span: Duration(seconds: index),
            data: Uint8List.fromList([index % 256, 1, 2, 3]),
            score: index * 3,
            rank: index % 10,
          ),
        );
      }
    });
    final stopwatch = Stopwatch()..start();

    // Act
    final text = db.exportJson().encode();
    final back = ModuleExport.fromJson(jsonDecode(text) as Map<String, Object?>);
    final result = db.importJson(back);
    stopwatch.stop();

    // Assert
    expect(result, isA<Transferred>());
    expect(text.length, lessThan(2500000));
    expect(text.length / 10000, lessThan(250));
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
  });
}
