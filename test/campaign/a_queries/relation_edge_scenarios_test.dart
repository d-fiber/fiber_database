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
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog_bed.dart';
import '../../support/tables/library/author_id.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/book_id.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_seed.dart';

void main() {
  late LeaseTracker leases;
  late LibrarySeed seed;
  late LibraryTables db;

  setUp(() async {
    leases = LeaseTracker();
    seed = await LibrarySeed.seed(leases);
    db = seed.db;
  });

  tearDown(() => leases.release());

  List<String> titles(List<Book> books) => books.map((book) => book.title).toList();

  group('the columns of a nullable relation', () {
    test('order the rows without a related row first, ascending, and last, '
        'descending', () {
      // Act
      final ascending = db.books.order(column: (b) => b.coauthor.name).order(column: (b) => b.title).get();
      final descending = db.books
          .order(column: (b) => b.coauthor.name, isDescending: true)
          .order(column: (b) => b.title)
          .get();

      // Assert
      expect(titles(ascending), ['Indiana', 'Les Contemplations', 'Les Misérables', 'Notre-Dame de Paris']);
      expect(titles(descending).first, 'Notre-Dame de Paris');
    });

    test('neq keeps the rows without a related row, as a null column does, '
        'and not keeps them too', () {
      // Act
      final neq = db.books.where((b) => b.coauthor.name.neq('George Sand')).order(column: (b) => b.id).get();
      final not = db.books
          .where((b) => b.not((b) => b.coauthor.name.eq('George Sand')))
          .order(column: (b) => b.id)
          .get();
      final twoDeep = db.books.where((b) => b.coauthor.country.name.neq('Belgique')).count();

      // Assert
      expect(titles(neq), ['Les Misérables', 'Les Contemplations', 'Indiana']);
      expect(titles(not), titles(neq));
      expect(twoDeep, 4);
    });

    test('min and max skip the rows without a related row', () {
      // Act
      final min = db.books.all.min((b) => b.coauthor.name);
      final max = db.authors.all.max((a) => a.country.name);

      // Assert
      expect(min, 'George Sand');
      expect(max, 'France');
    });

    test('a projection and a group read null for the rows without a related '
        'row', () {
      // Act
      final names = db.books.order(column: (b) => b.id).select((b) => b.coauthor.name).get();
      final groups = db.authors.groupBy((a) => a.country.name).count().orderByKey().get();

      // Assert
      expect(names, [null, 'George Sand', null, null]);
      expect(groups.first.key, isNull);
    });
  });

  group('lists and reverse relations nested in conditions', () {
    test('not of any of a list keeps the rows with an empty list', () {
      // Act
      final rows = db.books
          .where((b) => b.not((b) => b.tags.any((t) => t.label.eq('novel'))))
          .order(column: (b) => b.id)
          .get();

      // Assert
      expect(titles(rows), ['Les Contemplations', 'Indiana']);
    });

    test('an any of a group inside the any of a list keeps the rows one item '
        'of which meets one of the conditions', () {
      // Act
      final rows = db.books
          .where((b) => b.tags.any((t) => t.any((t) => t.label.eq('poetry')..label.eq('classic'))))
          .order(column: (b) => b.id)
          .get();

      // Assert
      expect(titles(rows), ['Les Misérables', 'Les Contemplations']);
    });

    test('a reverse relation whose rows meet a condition on their list', () {
      // Act
      final poets = db.authors.where((a) => a.booksAsAuthor.any((b) => b.tags.any((t) => t.label.eq('poetry')))).get();
      final notPoets = db.authors
          .where((a) => a.not((a) => a.booksAsAuthor.any((b) => b.tags.any((t) => t.label.eq('poetry')))))
          .order(column: (a) => a.id)
          .get();

      // Assert
      expect(poets.map((a) => a.name), ['Victor Hugo']);
      expect(notPoets.map((a) => a.name), ['George Sand', 'Anonymous']);
    });

    test('including gives an empty list to a row whose relation holds no '
        'row, and reads within the limit of the query', () {
      // Act
      final all = db.authors.order(column: (a) => a.id).including((a) => a.booksAsAuthor).get();
      final limited = db.authors.order(column: (a) => a.id).limit(1).including((a) => a.booksAsAuthor).get();
      final none = db.authors.where((a) => a.name.eq('Nobody')).including((a) => a.booksAsAuthor).first();

      // Assert
      expect(all.map((row) => row.items.length).toList(), [3, 1, 0]);
      expect(limited.single.value.name, 'Victor Hugo');
      expect(none, isNull);
    });
  });

  group('keys', () {
    test('key().get of a key no row holds answers null, for every kind of key', () {
      // Act
      final book = db.books.key(const BookId(999)).get();
      final author = db.authors.key(const AuthorId(-1)).get();
      final country = db.countries.key('zz').get();
      final empty = db.countries.key('').get();

      // Assert
      expect(book, isNull);
      expect(author, isNull);
      expect(country, isNull);
      expect(empty, isNull);
    });

    test('an isIn of more than a hundred extension-type keys finds the '
        'rows', () {
      // Arrange
      final keys = [for (var index = 1000; index < 1150; index++) BookId(index), seed.indiana.id, seed.miserables.id];

      // Act
      final rows = db.books.where((b) => b.id.isIn(keys)).order(column: (b) => b.id).get();

      // Assert
      expect(titles(rows), ['Les Misérables', 'Indiana']);
    });
  });

  group('joins', () {
    test('a join filtered on both sides and ordered by both, then '
        'bounded', () {
      // Act
      final rows = db.authors
          .join(other: db.books, on: (a, b) => b.author.id.eqColumn(a.id))
          .where((a, b) {
            a.country.id.eq('fr');
            b.pages.gt(0);
          })
          .order(column: (a, _) => a.name)
          .order(column: (_, b) => b.pages, isDescending: true)
          .offset(1)
          .limit(2)
          .get();

      // Assert
      expect(rows.map((row) => row.second.title).toList(), ['Notre-Dame de Paris', 'Les Contemplations']);
    });

    test('first, count and exists of a join follow its limit, and a limit '
        'of zero reads nothing', () {
      // Arrange
      final join = db.authors
          .join(other: db.books, on: (a, b) => b.author.id.eqColumn(a.id))
          .order(column: (_, b) => b.title);

      // Act
      final first = join.first();
      final limited = join.limit(2).count();
      final zero = join.limit(0);

      // Assert
      expect(first?.second.title, 'Indiana');
      expect(limited, 2);
      expect(zero.get(), isEmpty);
      expect(zero.count(), 0);
      expect(zero.exists(), isFalse);
      expect(zero.first(), isNull);
    });

    test('countPerFirst of an inner join leaves out the rows that match '
        'nothing, and of a left join counts them 0', () {
      // Act
      final inner = db.authors
          .join(other: db.books, on: (a, b) => b.author.id.eqColumn(a.id))
          .order(column: (a, _) => a.id)
          .countPerFirst();
      final left = db.authors
          .leftJoin(other: db.books, on: (a, b) => b.author.id.eqColumn(a.id))
          .order(column: (a, _) => a.id)
          .countPerFirst();
      final unmatched = db.authors
          .leftJoin(other: db.books, on: (a, b) => b.author.id.eqColumn(a.id))
          .withoutMatch()
          .get();

      // Assert
      expect(inner.map((row) => row.count).toList(), [3, 1]);
      expect(left.map((row) => row.count).toList(), [3, 1, 0]);
      expect(unmatched.single.first.name, 'Anonymous');
      expect(unmatched.single.second, isNull);
    });
  });

  group('converters and enums that fail on read', () {
    late CatalogTables catalog;

    setUp(() async => catalog = await initializeCatalog(leases));

    test('a value its converter cannot read makes every read of that row '
        'throw, while the reads of other columns go on', () {
      // Arrange
      final writer = writerOf(db: catalog, name: 'W');
      final novel = novelOf(db: catalog, writer: writer, title: 'T');
      catalog.database.execute("UPDATE catalog_novels SET price = 'garbage' WHERE id = ?", [novel.id]);

      // Act
      Object? find() => catalog.novels.key(novel.id).get();
      Object? get() => catalog.novels.all.get();
      final count = catalog.novels.all.count();
      final titles = catalog.novels.all.select((o) => o.title).get();

      // Assert
      expect(find, throwsFormatException);
      expect(get, throwsFormatException);
      expect(count, 1);
      expect(titles, ['T']);
    });

    test('an enum kept by index reads an index past its values as a '
        'DatabaseUnknownValueError', () {
      // Arrange
      final writer = writerOf(db: catalog, name: 'W');
      final novel = novelOf(db: catalog, writer: writer, title: 'T');
      catalog.database.execute('UPDATE catalog_novels SET genre = 99 WHERE id = ?', [novel.id]);

      // Act
      Object? find() => catalog.novels.key(novel.id).get();
      Object? group() => catalog.novels.groupBy((o) => o.genre).count().get();

      // Assert
      expect(find, throwsA(isA<DatabaseUnknownValueError>()));
      expect(group, throwsA(isA<DatabaseUnknownValueError>()));
    });

    test('a Uri its converter cannot parse throws on read', () {
      // Arrange
      final writer = writerOf(db: catalog, name: 'W');
      catalog.database.execute("UPDATE catalog_writers SET homepage = 'http://[' WHERE id = ?", [writer.id]);

      // Act
      Object? find() => catalog.writers.key(writer.id).get();

      // Assert
      expect(find, throwsFormatException);
    });
  });

  group('reads inside a transaction', () {
    test('see the writes of the transaction, and the reads after a rollback '
        'see none of them', () {
      // Arrange
      var inside = -1;
      var insideFilter = -1;
      var insideJoin = -1;

      // Act
      try {
        db.transaction(() {
          db.books.insert(BookDraft(title: 'Lost', author: seed.sand));
          inside = db.books.all.count();
          insideJoin = db.authors
              .join(other: db.books, on: (a, b) => b.author.id.eqColumn(a.id))
              .where((_, b) => b.title.eq('Lost'))
              .count();
          insideFilter = db.books.where((b) => b.title.eq('Lost')).count();
          throw const FormatException('undo');
        });
      } on FormatException {
        // The transaction is rolled back.
      }

      // Assert
      expect(inside, 5);
      expect(insideJoin, 1);
      expect(insideFilter, 1);
      expect(db.books.all.count(), 4);
    });
  });
}
