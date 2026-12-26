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
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/statements.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library/tag.dart';
import '../../support/tables/library_bed.dart';
import '../../support/tables/library_seed.dart';

/// The statements a read runs are written once and found again: these
/// scenarios check that what is remembered never changes what is read.
void main() {
  group('the quoted names', () {
    test('a name quoted twice gives the same text', () {
      // Arrange
      const name = 'library_books_tags';

      // Act
      final first = sqlIdentifier.quote(name);
      final second = sqlIdentifier.quote(name);

      // Assert
      expect(first, '"library_books_tags"');
      expect(second, first);
    });

    test('a name refused once is refused again', () {
      // Arrange
      const name = 'books"; DROP TABLE x; --';

      // Act
      void quote() => sqlIdentifier.quote(name);

      // Assert
      expect(quote, throwsFormatException);
      expect(quote, throwsFormatException);
    });

    test('names past the memory of the quotes are still quoted, and a bad '
        'name is still refused', () {
      // Arrange
      final names = [for (var index = 0; index < 10000; index++) 'c$index'];

      // Act
      final quoted = names.map(sqlIdentifier.quote).toList();

      // Assert
      expect(quoted.first, '"c0"');
      expect(quoted.last, '"c9999"');
      expect(sqlIdentifier.quote('c0'), '"c0"');
      expect(() => sqlIdentifier.quote('C0'), throwsFormatException);
      expect(() => sqlIdentifier.quote(''), throwsFormatException);
    });
  });

  group('the lists read with their rows', () {
    late LeaseTracker leases;
    late LibraryTables db;
    late List<Author> authors;
    late List<Tag> tags;

    setUp(() async {
      leases = LeaseTracker();
      db = await initializeLibrary(leases: leases);
      authors = db.authors.all.insert([
        for (var index = 0; index < 3; index++)
          AuthorDraft(name: 'Author $index', address: LibrarySeed.addressIn('City $index')),
      ]).orThrow();
      tags = db.tags.all.insert([for (var index = 0; index < 5; index++) TagDraft('tag $index')]).orThrow();
    });

    tearDown(() => leases.release());

    List<Book> books(int count) => db.books.all.insert([
      for (var index = 0; index < count; index++)
        BookDraft(
          title: 'Book $index',
          author: authors[index % authors.length],
          tags: [tags[index % tags.length], tags[(index + 2) % tags.length], tags[index % tags.length]],
        ),
    ]).orThrow();

    List<String> labelsOf(Book book) => [for (final tag in book.tags) tag.label];

    test('two reads of one row run the same text for its list', () {
      // Arrange
      final stored = books(2);

      // Act
      final first = statementsDuring(database: db.database, action: () => db.books.key(stored.first.id).get());
      final second = statementsDuring(database: db.database, action: () => db.books.key(stored.last.id).get());

      // Assert
      expect(first, hasLength(2));
      expect(second, hasLength(2));
      expect(
        second.last.replaceAll(RegExp(r'IN \(\d+\)'), 'IN (?)'),
        first.last.replaceAll(RegExp(r'IN \(\d+\)'), 'IN (?)'),
      );
    });

    test('a list reads in its order, an item listed twice included, by key().get, '
        'get, a page and a join', () {
      // Arrange
      final stored = books(3);
      final expected = [for (final book in stored) labelsOf(book)];

      // Act
      final found = [for (final book in stored) db.books.key(book.id).get()!];
      final read = db.books.all.order(column: (b) => b.id).get();
      final page = db.books.all.page(const TablePageRequest(size: 10)).items;
      final joined = db.books
          .join(other: db.authors, on: (first, second) => first.author.id.eqColumn(second.id))
          .order(column: (first, second) => first.id)
          .get();

      // Assert
      expect(found.map(labelsOf), expected);
      expect(read.map(labelsOf), expected);
      expect(page.map(labelsOf), expected);
      expect(joined.map((row) => labelsOf(row.first)), expected);
      expect(expected.first, ['tag 0', 'tag 2', 'tag 0']);
    });

    test('the lists of more rows than a statement binds one by one read the '
        'same as a few', () {
      // Arrange
      final stored = books(250);

      // Act
      final read = db.books.all.order(column: (b) => b.id).get();
      final few = db.books
          .where((b) => b.id.isIn([for (final book in stored.take(3)) book.id]))
          .order(column: (b) => b.id)
          .get();

      // Assert
      expect(read, hasLength(250));
      expect(read.map(labelsOf), [for (final book in stored) labelsOf(book)]);
      expect(few.map(labelsOf), read.take(3).map(labelsOf));
    });

    test('the lists read the same once the tables open again on another '
        'database', () async {
      // Arrange
      books(2);
      final before = db.books.all.order(column: (b) => b.id).get();
      leases.release();
      db = await initializeLibrary(leases: leases);
      authors = db.authors.all.insert([
        AuthorDraft(name: 'Other', address: LibrarySeed.addressIn('Elsewhere')),
      ]).orThrow();
      tags = db.tags.all.insert(const [TagDraft('x'), TagDraft('y')]).orThrow();

      // Act
      final book = db.books.insert(BookDraft(title: 'B', author: authors.single, tags: tags)).orThrow();
      final read = db.books.key(book.id).get()!;

      // Assert
      expect(before.map(labelsOf), [
        ['tag 0', 'tag 2', 'tag 0'],
        ['tag 1', 'tag 3', 'tag 1'],
      ]);
      expect(labelsOf(read), ['x', 'y']);
    });
  });
}
