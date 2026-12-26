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

import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/statements.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library/tag.dart';
import '../../support/tables/library_bed.dart';
import '../../support/tables/library_seed.dart';

/// Runs [action] and answers how long it took, in milliseconds.
int timed(void Function() action) {
  final stopwatch = Stopwatch()..start();
  action();
  return stopwatch.elapsedMilliseconds;
}

void main() {
  late LeaseTracker leases;
  late LibraryTables db;
  late List<Author> authors;
  late List<Tag> tags;

  const books = 10000;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeLibrary(leases: leases);
    authors = db.authors.all.insert([
      for (var index = 0; index < 500; index++)
        AuthorDraft(name: 'Author $index', address: LibrarySeed.addressIn('City ${index % 50}')),
    ]).orThrow();
    tags = db.tags.all.insert([for (var index = 0; index < 50; index++) TagDraft('tag $index')]).orThrow();
  });

  tearDown(() => leases.release());

  List<BookDraft> drafts() => [
    for (var index = 0; index < books; index++)
      BookDraft(
        title: 'Book $index',
        author: authors[index % authors.length],
        coauthor: index.isEven ? authors[(index + 1) % authors.length] : null,
        tags: [tags[index % tags.length], tags[(index * 7) % tags.length]],
        isbn: 'isbn $index',
        pages: index,
      ),
  ];

  test('ten thousand books, each with an author and two tags, are written '
      'with all.insert in under 5 s', () {
    // Arrange
    final rows = drafts();

    // Act
    final elapsed = timed(() => db.books.all.insert(rows).orThrow());

    // Assert
    expect(db.books.all.count(), books);
    expect(countRows(database: db.database, table: 'library_books_tags'), books * 2);
    expect(elapsed, lessThan(5000));
  });

  test('ten thousand books are read with their authors and tags in two '
      'statements and under 3 s', () {
    // Arrange
    db.books.all.insert(drafts()).orThrow();

    // Act
    late List<Book> read;
    late List<String> statements;
    final elapsed = timed(
      () => statements = statementsDuring(database: db.database, action: () => read = db.books.all.get()),
    );

    // Assert
    expect(read, hasLength(books));
    expect(read.last.author.name, 'Author 499');
    expect(read.last.tags, hasLength(2));
    expect(statements, hasLength(2));
    expect(elapsed, lessThan(3000));
  });

  test('filters across relations and a list on ten thousand books take '
      'under 2 s', () {
    // Arrange
    db.books.all.insert(drafts()).orThrow();

    // Act
    late int byAuthor;
    late int byTag;
    late int byCity;
    final elapsed = timed(() {
      byAuthor = db.books.where((b) => b.author.name.eq('Author 7')).count();
      byTag = db.books.where((b) => b.tags.any((t) => t.label.eq('tag 3'))).count();
      byCity = db.books
          .where((b) => b.author.address.city.eq('City 7'))
          .order(column: (b) => b.author.name)
          .limit(100)
          .get()
          .length;
    });

    // Assert
    expect(byAuthor, books ~/ authors.length);
    expect(byTag, greaterThan(0));
    expect(byCity, 100);
    expect(elapsed, lessThan(2000));
  });

  test('joins of ten thousand books with their authors and with themselves '
      'take under 3 s', () {
    // Arrange
    db.books.all.insert(drafts()).orThrow();

    // Act
    late int pairs;
    late int counted;
    late int page;
    final elapsed = timed(() {
      pairs = db.books
          .join(other: db.authors, on: (first, second) => first.author.id.eqColumn(second.id))
          .where((first, second) => second.address.city.eq('City 3'))
          .count();
      counted = db.authors
          .leftJoin(other: db.books, on: (first, second) => second.author.id.eqColumn(first.id))
          .countPerFirst()
          .length;
      page = db.books
          .join(other: db.books, on: (first, second) => first.isbn.eqColumn(second.isbn))
          .order(column: (first, second) => first.title)
          .limit(500)
          .get()
          .length;
    });

    // Assert
    expect(pairs, books ~/ 50);
    expect(counted, authors.length);
    expect(page, 500);
    expect(elapsed, lessThan(3000));
  });
}
