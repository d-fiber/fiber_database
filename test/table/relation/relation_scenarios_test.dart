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
import '../../support/tables/library/address.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/author_id.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library/geo.dart';
import '../../support/tables/library/tag.dart';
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

  List<String> labels(Book? book) => (book?.tags ?? const <Tag>[]).map((tag) => tag.label).toList();

  int links() => countRows(database: db.database, table: 'library_books_tags');

  group('reads', () {
    test('a book reads back with its author, the country of the author, '
        'its address and its tags in order', () {
      // Arrange
      final id = seed.miserables.id;

      // Act
      final book = db.books.key(id).get();

      // Assert
      expect(book?.author.name, 'Victor Hugo');
      expect(book?.author.country?.name, 'France');
      expect(book?.author.address.city, 'Paris');
      expect(book?.author.address.geo.lat, 1);
      expect(book?.coauthor, isNull);
      expect(labels(book), ['novel', 'classic']);
    });

    test('a nullable relation reads the row, or null when there is none', () {
      // Arrange
      final ids = [seed.notreDame.id, seed.indiana.id];

      // Act
      final books = ids.map((id) => db.books.key(id).get()).toList();
      final anonymous = db.authors.key(seed.anonymous.id).get();

      // Assert
      expect(books[0]?.coauthor?.name, 'George Sand');
      expect(books[0]?.coauthor?.country?.id, 'fr');
      expect(books[1]?.coauthor, isNull);
      expect(anonymous?.country, isNull);
    });

    test('a read costs one statement plus one per list, whatever the number '
        'of rows', () {
      // Arrange
      db.books.all.insert([
        for (var index = 0; index < 50; index++)
          BookDraft(title: 'Book $index', author: seed.sand, coauthor: seed.hugo, tags: [seed.poetry, seed.novel]),
      ]);

      // Act
      late final List<Book> books;
      final statements = statementsDuring(database: db.database, action: () => books = db.books.all.get());
      final single = statementsDuring(database: db.database, action: () => db.books.key(seed.miserables.id).get());

      // Assert
      expect(books, hasLength(54));
      expect(labels(books.last), ['poetry', 'novel']);
      expect(statements, hasLength(2));
      expect(single, hasLength(2));
    });

    test('without leaves the list empty and skips its statement', () {
      // Arrange
      final query = db.books.all.without((b) => b.tags);

      // Act
      late final List<Book> books;
      final statements = statementsDuring(database: db.database, action: () => books = query.get());

      // Assert
      expect(statements, hasLength(1));
      expect(books.map((book) => book.tags).toList(), everyElement(isEmpty));
      expect(books.first.author.name, 'Victor Hugo');
    });

    test('an embedded object reads back as written, its nullable field '
        'included', () {
      // Arrange
      const address = Address(
        street: '6 place des Vosges',
        city: 'Paris',
        geo: Geo(lat: 48.85, lng: 2.36),
        zip: '75004',
      );

      // Act
      final author = db.authors.insert(const AuthorDraft(name: 'Juliette', address: address)).orThrow();
      final read = db.authors.key(author.id).get();

      // Assert
      expect(read?.address.street, '6 place des Vosges');
      expect(read?.address.zip, '75004');
      expect(read?.address.geo.lng, 2.36);
      expect(db.authors.key(seed.hugo.id).get()?.address.zip, isNull);
    });

    test('an item listed twice keeps both of its places', () {
      // Arrange
      final draft = BookDraft(title: 'Twice', author: seed.hugo, tags: [seed.novel, seed.poetry, seed.novel]);

      // Act
      final book = db.books.insert(draft).orThrow();

      // Assert
      expect(labels(db.books.key(book.id).get()), ['novel', 'poetry', 'novel']);
    });
  });

  group('filters', () {
    test('a filter on a column of the related row', () {
      // Arrange
      final table = db.books;

      // Act
      final books = table.where((b) => b.author.name.eq('George Sand')).get();

      // Assert
      expect(titles(books), ['Indiana']);
    });

    test('a nullable relation filters by its absence and by its columns', () {
      // Arrange
      final table = db.books;

      // Act
      final alone = table.where((b) => b.coauthor.isNull()).count();
      final together = table.where((b) => b.coauthor.isNotNull()).get();
      final bySand = table.where((b) => b.coauthor.name.eq('George Sand')).count();

      // Assert
      expect(alone, 3);
      expect(titles(together), ['Notre-Dame de Paris']);
      expect(bySand, 1);
    });

    test('a filter two relations deep and on an embedded column', () {
      // Arrange
      final books = db.books;
      final authors = db.authors;

      // Act
      final french = books.where((b) => b.author.country.name.eq('France')).count();
      final parisians = authors.where((a) => a.address.city.eq('Paris')..address.geo.lat.gt(0)).get();
      final byCity = books.where((b) => b.author.address.city.eq('Nohant')).get();

      // Assert
      expect(french, 4);
      expect(parisians.map((author) => author.name).toList(), ['Victor Hugo']);
      expect(titles(byCity), ['Indiana']);
    });

    test('any item of a list meets a condition, or none does', () {
      // Arrange
      final table = db.books;

      // Act
      final novels = table.where((b) => b.tags.any((t) => t.label.eq('novel'))).order(column: (b) => b.id).get();
      final others = table
          .where((b) => b.not((b) => b.tags.any((t) => t.label.eq('novel'))))
          .order(column: (b) => b.id)
          .get();

      // Assert
      expect(titles(novels), ['Les Misérables', 'Notre-Dame de Paris']);
      expect(titles(others), ['Les Contemplations', 'Indiana']);
    });

    test('an order by a column of the related row, then a page', () {
      // Arrange
      final table = db.books;

      // Act
      final page = table.order(column: (b) => b.author.name).order(column: (b) => b.title).offset(1).limit(2).get();

      // Assert
      expect(titles(page), ['Les Contemplations', 'Les Misérables']);
    });

    test('count, exists, first and one read across relations', () {
      // Arrange
      final byHugo = db.books.where((b) => b.author.name.eq('Victor Hugo'));

      // Act
      final count = byHugo.count();
      final isExisting = byHugo.exists();
      final first = byHugo.order(column: (b) => b.pages).first();
      final one = db.books.where((b) => b.tags.any((t) => t.label.eq('poetry'))).one();

      // Assert
      expect(count, 3);
      expect(isExisting, isTrue);
      expect(first?.title, 'Les Contemplations');
      expect(one?.title, 'Les Contemplations');
    });

    test('an update and a delete filtered on related rows', () {
      // Arrange
      final before = links();

      // Act
      final updated = db.books.where((b) => b.author.name.eq('George Sand')).update((o) => o.incrementPages(10));
      final deleted = db.books.where((b) => b.tags.any((t) => t.label.eq('poetry'))).delete();

      // Assert
      expect(updated.orThrow(), 1);
      expect(db.books.key(seed.indiana.id).get()?.pages, 10);
      expect(deleted.orThrow(), 1);
      expect(db.books.key(seed.contemplations.id).get(), isNull);
      expect(links(), before - 1);
    });
  });

  group('writes', () {
    test('a book whose author is not stored is rejected and not written', () {
      // Arrange
      final ghost = Author(id: const AuthorId(99), name: 'Ghost', address: LibrarySeed.addressIn('Nowhere'));

      // Act
      final result = db.books.insert(BookDraft(title: 'Lost', author: ghost));

      // Assert
      expect(
        result,
        isA<Rejected<Book>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.foreignKey),
      );
      expect(db.books.all.count(), 4);
    });

    test('a book whose tag is not stored is rejected, and neither the book '
        'nor its other links are kept', () {
      // Arrange
      final before = links();
      final draft = BookDraft(
        title: 'Lost',
        author: seed.hugo,
        tags: [
          seed.novel,
          const Tag(id: 99, label: 'ghost'),
        ],
      );

      // Act
      final result = db.books.insert(draft);

      // Assert
      expect(result, isA<Rejected<Book>>());
      expect(db.books.all.count(), 4);
      expect(links(), before);
    });

    test('orThrow of a write rejected for a missing row says what to do', () {
      // Arrange
      final draft = BookDraft(
        title: 'Lost',
        author: seed.hugo,
        tags: [const Tag(id: 99, label: 'ghost')],
      );

      // Act
      Book insert() => db.books.insert(draft).orThrow();

      // Assert
      expect(
        insert,
        throwsA(
          isA<DatabaseWriteRejectedError>().having(
            (error) => error.message,
            'message',
            contains('a related row is not stored, insert it first'),
          ),
        ),
      );
    });

    test('an update of a model writes its list again, in its new order', () {
      // Arrange
      final changed = Book(
        id: seed.miserables.id,
        title: 'Les Misérables',
        author: seed.sand,
        tags: [seed.classic, seed.poetry],
      );

      // Act
      final count = db.books.update(changed).orThrow();

      // Assert
      final read = db.books.key(seed.miserables.id).get();
      expect(count, 1);
      expect(read?.author.name, 'George Sand');
      expect(labels(read), ['classic', 'poetry']);
      expect(links(), 4);
    });

    test('a save writes a new book with its list, and replaces the list '
        'of a stored one', () {
      // Arrange
      final replaced = Book(id: seed.notreDame.id, title: 'Notre-Dame', author: seed.hugo, tags: [seed.poetry]);

      // Act
      final stored = db.books.save(replaced).orThrow();

      // Assert
      expect(stored.title, 'Notre-Dame');
      expect(labels(db.books.key(seed.notreDame.id).get()), ['poetry']);
      expect(db.books.key(seed.notreDame.id).get()?.coauthor, isNull);
    });

    test('a typed update sets a related row and an embedded object', () {
      // Arrange
      final address = LibrarySeed.addressIn('Guernesey');

      // Act
      db.books.where((b) => b.id.eq(seed.indiana.id)).update((o) => o.coauthor(seed.anonymous));
      db.authors.where((a) => a.id.eq(seed.hugo.id)).update((o) => o.address(address)..country(null));

      // Assert
      expect(db.books.key(seed.indiana.id).get()?.coauthor?.name, 'Anonymous');
      final hugo = db.authors.key(seed.hugo.id).get();
      expect(hugo?.address.city, 'Guernesey');
      expect(hugo?.country, isNull);
    });

    test('an author still related to is kept, and a deleted book takes its '
        'links with it', () {
      // Arrange
      final before = links();

      // Act
      final author = db.authors.key(seed.sand.id).delete();
      final book = db.books.key(seed.miserables.id).delete();

      // Assert
      expect(
        author,
        isA<Rejected<int>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.foreignKey),
      );
      expect(db.authors.key(seed.sand.id).get(), isNotNull);
      expect(book.orThrow(), 1);
      expect(links(), before - 2);
    });

    test('a deleted tag leaves the lists that held it, as its onDelete '
        'says', () {
      // Arrange
      final tag = seed.classic;

      // Act
      final deleted = db.tags.key(tag.id).delete();

      // Assert
      expect(deleted.orThrow(), 1);
      expect(labels(db.books.key(seed.miserables.id).get()), ['novel']);
    });

    test('all.insert keeps every book and every list, or none of them', () {
      // Arrange
      final drafts = [
        BookDraft(title: 'One', author: seed.hugo, tags: [seed.novel]),
        BookDraft(
          title: 'Two',
          author: seed.hugo,
          tags: [const Tag(id: 99, label: 'ghost')],
        ),
      ];
      final before = links();

      // Act
      final result = db.books.all.insert(drafts);

      // Assert
      expect(result, isA<Rejected<List<Book>>>());
      expect(db.books.all.count(), 4);
      expect(links(), before);
    });

    test('a transaction rolled back undoes the books and their lists', () {
      // Arrange
      final before = links();

      // Act
      void write() => db.transaction(() {
        db.books.insert(BookDraft(title: 'Gone', author: seed.hugo, tags: [seed.novel]));
        throw StateError('undo');
      });

      // Assert
      expect(write, throwsStateError);
      expect(db.books.all.count(), 4);
      expect(links(), before);
    });
  });

  group('stream', () {
    test('a stream of the books reads again when an author is renamed', () async {
      // Arrange
      final names = <List<String>>[];
      final subscription = db.books
          .where((b) => b.id.eq(seed.indiana.id))
          .stream()
          .listen((books) => names.add(books.map((book) => book.author.name).toList()));
      await pumpEventQueue();

      // Act
      db.authors.where((a) => a.id.eq(seed.sand.id)).update((o) => o.name('Aurore Dupin'));
      await pumpEventQueue();

      // Assert
      await subscription.cancel();
      expect(names, [
        ['George Sand'],
        ['Aurore Dupin'],
      ]);
    });

    test('a stream of the books reads again when a tag changes, once for the '
        'writes of one run', () async {
      // Arrange
      final seen = <List<String>>[];
      final subscription = db.books
          .where((b) => b.id.eq(seed.notreDame.id))
          .stream()
          .listen((books) => seen.add(labels(books.single)));
      await pumpEventQueue();

      // Act
      db.tags.where((t) => t.id.eq(seed.novel.id)).update((o) => o.label('roman'));
      db.books.update(
        Book(id: seed.notreDame.id, title: 'Notre-Dame de Paris', author: seed.hugo, tags: [seed.novel, seed.classic]),
      );
      await pumpEventQueue();

      // Assert
      await subscription.cancel();
      expect(seen, [
        ['novel'],
        ['roman', 'classic'],
      ]);
    });
  });
}
