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
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/note.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/values/note_id.dart';
import '../../support/tables/values/priority.dart';

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
    notes.notes.all.insert(const [
      NoteDraft(text: 'learn dart', priority: Priority.high),
      NoteDraft(text: 'Learn SQL'),
      NoteDraft(text: 'buy milk 🥛', priority: Priority.low),
      NoteDraft(text: 'walk the dog'),
      NoteDraft(text: '100% done_ok'),
    ]);
    notes.notes.where((o) => o.text.eq('learn dart')).update((o) => o.pinnedAt(DateTime.utc(2026, 1, 3)));
    notes.notes.where((o) => o.text.eq('walk the dog')).update((o) => o.pinnedAt(DateTime.utc(2026)));
  });

  tearDown(() => leases.release());

  List<String> texts(List<Note> rows) => rows.map((row) => row.text).toList();

  group('comparisons', () {
    test('eq and neq', () {
      // Arrange
      final table = notes.notes;

      // Act
      final equal = table.where((o) => o.text.eq('Learn SQL')).get();
      final other = table.where((o) => o.priority.neq(Priority.normal)).get();

      // Assert
      expect(texts(equal), ['Learn SQL']);
      expect(texts(other), ['learn dart', 'buy milk 🥛']);
    });

    test('eq null and neq null check the nulls', () {
      // Arrange
      final table = notes.notes;

      // Act
      final unpinned = table.where((o) => o.pinnedAt.eq(null)).count();
      final pinned = table.where((o) => o.pinnedAt.neq(null)).count();

      // Assert
      expect(unpinned, 3);
      expect(pinned, 2);
    });

    test('gt, gte, lt, lte and between on keys and dates', () {
      // Arrange
      final table = notes.notes;

      // Act
      final after = table.where((o) => o.id.gt(const NoteId(3))).count();
      final from = table.where((o) => o.id.gte(const NoteId(3))).count();
      final before = table.where((o) => o.id.lt(const NoteId(3))).count();
      final upTo = table.where((o) => o.id.lte(const NoteId(3))).count();
      final within = table.where((o) => o.id.between(low: const NoteId(2), high: const NoteId(4))).count();
      final recent = table.where((o) => o.pinnedAt.gt(DateTime.utc(2026, 1, 2))).get();

      // Assert
      expect([after, from, before, upTo, within], [2, 3, 2, 3, 3]);
      expect(texts(recent), ['learn dart']);
    });

    test('a null bound matches nothing', () {
      // Arrange
      final table = notes.notes;

      // Act
      final greater = table.where((o) => o.pinnedAt.gt(null)).count();
      final between = table.where((o) => o.pinnedAt.between(low: null, high: DateTime.utc(2030))).count();

      // Assert
      expect(greater, 0);
      expect(between, 0);
    });

    test('isIn, an empty list and a null in the list', () {
      // Arrange
      final table = notes.notes;

      // Act
      final some = table.where((o) => o.priority.isIn([Priority.low, Priority.high])).count();
      final none = table.where((o) => o.text.isIn(const [])).count();
      final withNull = table.where((o) => o.pinnedAt.isIn([null, DateTime.utc(2026)])).count();

      // Assert
      expect(some, 2);
      expect(none, 0);
      expect(withNull, 4);
    });

    test('isNull and isNotNull', () {
      // Arrange
      final table = notes.notes;

      // Act
      final unpinned = table.where((o) => o.pinnedAt.isNull()).count();
      final pinned = table.where((o) => o.pinnedAt.isNotNull()).count();

      // Assert
      expect(unpinned, 3);
      expect(pinned, 2);
    });
  });

  group('texts', () {
    test('startsWith, endsWith and contains keep the case', () {
      // Arrange
      final table = notes.notes;

      // Act
      final starts = table.where((o) => o.text.startsWith('learn')).get();
      final ends = table.where((o) => o.text.endsWith('SQL')).get();
      final contains = table.where((o) => o.text.contains('dart')).get();

      // Assert
      expect(texts(starts), ['learn dart']);
      expect(texts(ends), ['Learn SQL']);
      expect(texts(contains), ['learn dart']);
    });

    test('an emoji counts as one character', () {
      // Arrange
      final table = notes.notes;

      // Act
      final ends = table.where((o) => o.text.endsWith('milk 🥛')).get();
      final starts = table.where((o) => o.text.startsWith('buy milk 🥛')).get();

      // Assert
      expect(texts(ends), ['buy milk 🥛']);
      expect(texts(starts), ['buy milk 🥛']);
    });

    test('containsIgnoringCase and like ignore the case', () {
      // Arrange
      final table = notes.notes;

      // Act
      final ignoring = table.where((o) => o.text.containsIgnoringCase('LEARN')).get();
      final like = table.where((o) => o.text.like('l_arn %')).get();

      // Assert
      expect(texts(ignoring), ['learn dart', 'Learn SQL']);
      expect(texts(like), ['learn dart', 'Learn SQL']);
    });

    test('the wildcards of LIKE are plain characters in a match', () {
      // Arrange
      final table = notes.notes;

      // Act
      final percent = table.where((o) => o.text.containsIgnoringCase('0%')).get();
      final underscore = table.where((o) => o.text.contains('_')).get();
      final noMatch = table.where((o) => o.text.containsIgnoringCase('n_')).get();

      // Assert
      expect(texts(percent), ['100% done_ok']);
      expect(texts(underscore), ['100% done_ok']);
      expect(noMatch, isEmpty);
    });

    test('an empty text matches every row', () {
      // Arrange
      final table = notes.notes;

      // Act
      final count = table.where((o) => o.text.contains('')).count();

      // Assert
      expect(count, 5);
    });
  });

  group('combinations', () {
    test('a cascade joins its conditions with and', () {
      // Arrange
      final table = notes.notes;

      // Act
      final rows = table.where((o) => o.text.containsIgnoringCase('learn')..pinnedAt.isNotNull()).get();

      // Assert
      expect(texts(rows), ['learn dart']);
    });

    test('any keeps the rows that meet one condition of its group', () {
      // Arrange
      final table = notes.notes;

      // Act
      final rows = table.where((o) => o.any((o) => o.priority.eq(Priority.low)..text.contains('SQL'))).get();

      // Assert
      expect(texts(rows), ['Learn SQL', 'buy milk 🥛']);
    });

    test('not keeps the rows where the group is false or unknown', () {
      // Arrange
      final table = notes.notes;

      // Act
      final rows = table.where((o) => o.not((o) => o.pinnedAt.gt(DateTime.utc(2026, 1, 2)))).count();

      // Assert
      expect(rows, 4);
    });

    test('two wheres are both kept', () {
      // Arrange
      final table = notes.notes;

      // Act
      final rows = table.where((o) => o.priority.eq(Priority.normal)).where((o) => o.pinnedAt.isNotNull()).get();

      // Assert
      expect(texts(rows), ['walk the dog']);
    });

    test('a where that writes nothing is refused', () {
      // Arrange
      final table = notes.notes;

      // Act
      void query() => table.where((o) => o).get();
      void group() => table.where((o) => o.any((o) => o)).get();

      // Assert
      expect(query, throwsA(isA<DatabaseEmptyFilterError>()));
      expect(group, throwsA(isA<DatabaseEmptyFilterError>()));
    });
  });

  group('order and pages', () {
    test('order sorts by several columns', () {
      // Arrange
      final table = notes.notes;

      // Act
      final rows = table.order(column: (o) => o.priority).order(column: (o) => o.text, isDescending: true).get();

      // Assert
      expect(texts(rows), ['learn dart', 'buy milk 🥛', 'walk the dog', 'Learn SQL', '100% done_ok']);
    });

    test('limit and offset read one page', () {
      // Arrange
      final table = notes.notes;

      // Act
      final page = table.order(column: (o) => o.id).offset(1).limit(2).get();
      final rest = table.order(column: (o) => o.id).offset(3).get();

      // Assert
      expect(texts(page), ['Learn SQL', 'buy milk 🥛']);
      expect(texts(rest), ['walk the dog', '100% done_ok']);
    });

    test('count and exists follow the limit', () {
      // Arrange
      final table = notes.notes;

      // Act
      final limited = table.all.limit(2).count();
      final all = table.all.count();
      final isSomeFound = table.where((o) => o.text.contains('dog')).exists();
      final isNoneFound = table.where((o) => o.text.contains('cat')).exists();

      // Assert
      expect(limited, 2);
      expect(all, 5);
      expect(isSomeFound, isTrue);
      expect(isNoneFound, isFalse);
    });

    test('first and one read a single row', () {
      // Arrange
      final table = notes.notes;

      // Act
      final first = table.order(column: (o) => o.id, isDescending: true).first();
      final one = table.where((o) => o.text.eq('Learn SQL')).one();
      final none = table.where((o) => o.text.eq('nothing')).one();

      // Assert
      expect(first?.text, '100% done_ok');
      expect(one?.text, 'Learn SQL');
      expect(none, isNull);
    });

    test('one throws when several rows match', () {
      // Arrange
      final query = notes.notes.where((o) => o.priority.eq(Priority.normal));

      // Act
      Note? read() => query.one();

      // Assert
      expect(read, throwsA(isA<DatabaseManyRowsError>()));
    });

    test('a negative limit is refused', () {
      // Arrange
      final query = notes.notes.all;

      // Act
      void limit() => query.limit(-1);

      // Assert
      expect(limit, throwsRangeError);
    });

    test('a query is kept and runs again on the rows of now', () {
      // Arrange
      final query = notes.notes.where((o) => o.text.contains('cat'));
      final before = query.count();

      // Act
      notes.notes.insert(const NoteDraft(text: 'feed the cat'));

      // Assert
      expect(before, 0);
      expect(query.count(), 1);
    });
  });

  group('values that look like SQL', () {
    test('are stored and found as plain text', () {
      // Arrange
      const injection = "'; DROP TABLE notes_notes; --";
      notes.notes.insert(const NoteDraft(text: injection));

      // Act
      final found = notes.notes.where((o) => o.text.eq(injection)).get();
      final contains = notes.notes.where((o) => o.text.contains("'; DROP")).get();
      final like = notes.notes.where((o) => o.text.like("%' OR 1=1 --")).count();

      // Assert
      expect(texts(found), [injection]);
      expect(texts(contains), [injection]);
      expect(like, 0);
      expect(notes.notes.all.count(), 6);
    });
  });
}
