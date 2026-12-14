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
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_seed.dart';

void main() {
  late LeaseTracker leases;
  late LibrarySeed seed;
  late LibraryTables db;

  setUp(() async {
    leases = LeaseTracker();
    seed = await LibrarySeed.open(leases);
    db = seed.db;
    db.loans.insertAll([
      LoanDraft(isbn: '111', at: DateTime.utc(2026, 1, 2)),
      LoanDraft(isbn: '111', at: DateTime.utc(2026, 3, 4)),
      LoanDraft(isbn: '444', at: DateTime.utc(2026, 5, 6)),
    ]);
  });

  tearDown(() => leases.releaseAll());

  JoinQuery2<Book, BookWhere, Author, AuthorWhere> booksWithAuthors() =>
      db.books.join(other: db.authors, on: (first, second) => first.author.id.eqColumn(second.id));

  test('an inner join reads each pair, filtered, ordered and bounded on '
      'either table', () {
    // Arrange
    final query = booksWithAuthors()
        .where((first, second) {
          second.name.eq('Victor Hugo');
          first.pages.gt(500);
        })
        .order(column: (first, second) => first.title, isDescending: true);

    // Act
    final rows = query.get();
    final first = query.limit(1).get();
    final count = query.count();

    // Assert
    expect(
      [for (final row in rows) '${row.first.title} / ${row.second.name}'],
      ['Notre-Dame de Paris / Victor Hugo', 'Les Misérables / Victor Hugo'],
    );
    expect(first.single.first.title, 'Notre-Dame de Paris');
    expect(count, 2);
  });

  test('a join on columns no field relates reads a book once per loan', () {
    // Arrange
    final query = db.books
        .join(other: db.loans, on: (first, second) => first.isbn.eqColumn(second.isbn))
        .order(column: (first, second) => second.at);

    // Act
    final rows = query.get();

    // Assert
    expect([for (final row in rows) row.first.title], ['Les Misérables', 'Les Misérables', 'Indiana']);
    expect(rows.first.second.at, DateTime.utc(2026, 1, 2));
    expect(query.count(), 3);
  });

  test('a left join keeps the rows that match nothing, with null', () {
    // Arrange
    final query = db.books
        .leftJoin(other: db.loans, on: (first, second) => first.isbn.eqColumn(second.isbn))
        .order(column: (first, second) => first.id);

    // Act
    final rows = query.get();
    final lonely = query.withoutMatch().get();

    // Assert
    expect(rows, hasLength(5));
    expect([for (final row in lonely) row.first.title], ['Notre-Dame de Paris', 'Les Contemplations']);
    expect([for (final row in lonely) row.second], [null, null]);
  });

  test('countPerFirst counts the matches of each row of the first table', () {
    // Arrange
    final query = db.authors
        .leftJoin(other: db.books, on: (first, second) => second.author.id.eqColumn(first.id))
        .order(column: (first, second) => first.id);

    // Act
    final counts = query.countPerFirst();

    // Assert
    expect(
      [for (final counted in counts) '${counted.value.name} ${counted.count}'],
      ['Victor Hugo 3', 'George Sand 1', 'Anonymous 0'],
    );
  });

  test('a left join whose condition reads a related row of the joined '
      'table', () {
    // Arrange
    final query = db.authors
        .leftJoin(
          other: db.books,
          on: (first, second) {
            second.author.id.eqColumn(first.id);
            second.coauthor.name.eq('George Sand');
          },
        )
        .order(column: (first, second) => first.id);

    // Act
    final rows = query.get();

    // Assert
    expect(
      [for (final row in rows) '${row.first.name}: ${row.second?.title}'],
      ['Victor Hugo: Notre-Dame de Paris', 'George Sand: null', 'Anonymous: null'],
    );
  });

  test('a join of three tables, the third one left', () {
    // Arrange
    final query = booksWithAuthors()
        .leftJoin(other: db.loans, on: (first, second, third) => third.isbn.eqColumn(first.isbn))
        .where((first, second, third) => second.name.eq('George Sand'));

    // Act
    final rows = query.get();
    final none = booksWithAuthors()
        .leftJoin(other: db.loans, on: (first, second, third) => third.isbn.eqColumn(first.isbn))
        .where((first, second, third) => first.title.eq('Les Contemplations'))
        .first();

    // Assert
    expect(rows.single.first.title, 'Indiana');
    expect(rows.single.second.name, 'George Sand');
    expect(rows.single.third?.isbn, '444');
    expect(none?.third, isNull);
    expect(query.count(), 1);
    expect(query.exists(), isTrue);
  });

  test('each side reads its related rows and its lists, in one statement '
      'per list', () {
    // Arrange
    final query = booksWithAuthors().where((first, second) => first.isbn.eq('111'));

    // Act
    late final List<Joined2<Book, Author>> rows;
    final statements = statementsDuring(database: db.database, action: () => rows = query.get());
    final bare = statementsDuring(
      database: db.database,
      action: () => query.without((first, second) => first.tags).get(),
    );

    // Assert
    expect([for (final tag in rows.single.first.tags) tag.label], ['novel', 'classic']);
    expect(rows.single.second.country?.name, 'France');
    expect(statements, hasLength(2));
    expect(bare, hasLength(1));
  });

  test('a watch of a join reads again when a table of either side '
      'changes', () async {
    // Arrange
    final counts = <int>[];
    final subscription = db.books
        .join(other: db.loans, on: (first, second) => first.isbn.eqColumn(second.isbn))
        .stream()
        .listen((rows) => counts.add(rows.length));
    await pumpEventQueue();

    // Act
    db.loans.insert(LoanDraft(isbn: '222', at: DateTime.utc(2026, 7)));
    await pumpEventQueue();
    db.books.where((b) => b.isbn.eq('444')).update((o) => o.isbn('555'));
    await pumpEventQueue();

    // Assert
    await subscription.cancel();
    expect(counts, [3, 4, 3]);
  });

  test('a join whose condition writes nothing is refused', () {
    // Arrange
    final books = db.books;

    // Act
    void join() => books.join(other: db.loans, on: (first, second) {});

    // Assert
    expect(join, throwsA(isA<DatabaseEmptyFilterError>()));
  });

  test('every value of a join is bound as a parameter', () {
    // Arrange
    const text = "x'); DROP TABLE library_books; --";

    // Act
    final count = booksWithAuthors().where((first, second) => second.name.eq(text)).count();

    // Assert
    expect(count, 0);
    expect(db.books.all.count(), 4);
  });
}
