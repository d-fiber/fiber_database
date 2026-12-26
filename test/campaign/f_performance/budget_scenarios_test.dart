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

import 'dart:async';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library/tag.dart';
import '../../support/tables/library_bed.dart';
import '../../support/tables/library_seed.dart';
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/node.dart';
import '../../support/tables/stress_bed.dart';
import '../../support/test_module.dart';

/// Generous budgets, ten to fifty times what a recent desktop takes, so that
/// only a change of order of magnitude fails them.
void main() {
  Duration time(void Function() work) {
    final stopwatch = Stopwatch()..start();
    work();
    return stopwatch.elapsed;
  }

  group('the start of the app', () {
    late List<DatabaseFolder> folders;

    setUp(() => folders = []);

    tearDown(() {
      for (final folder in folders) {
        folder.delete();
      }
    });

    const columns = 'id INTEGER PRIMARY KEY, name TEXT NOT NULL';

    List<TestModule> modules(int count) => [
      for (var index = 0; index < count; index++)
        TestModule(
          name: 'start$index',
          migrations: [
            DatabaseMigration.sql([
              'CREATE TABLE start${index}_items ($columns) STRICT',
              'CREATE INDEX start${index}_items_name ON start${index}_items (name)',
            ]),
            DatabaseMigration.sql(['ALTER TABLE start${index}_items ADD COLUMN note TEXT']),
          ],
        ),
    ];

    Future<List<DatabaseLease>> openAll({required DatabaseFolder folder, required List<TestModule> modules}) async {
      final database = await folder.open();
      return [for (final module in modules) await Database.open(module: module, database: database)];
    }

    test('twenty modules open a new encrypted file and migrate in under '
        '2 s, and open it again up to date in under 1 s', () async {
      // Arrange
      final folder = DatabaseFolder('start');
      folders.add(folder);
      final twenty = modules(20);

      // Act
      final first = Stopwatch()..start();
      final created = await openAll(folder: folder, modules: twenty);
      first.stop();
      for (final lease in created) {
        lease.release();
      }
      final second = Stopwatch()..start();
      final reopened = await openAll(folder: folder, modules: twenty);
      second.stop();

      // Assert
      expect(first.elapsed, lessThan(const Duration(seconds: 2)));
      expect(second.elapsed, lessThan(const Duration(seconds: 1)));
      expect(Database.versionOf(ModuleName('start19')), 2);
      for (final lease in reopened) {
        lease.release();
      }
      expect(Database.isInitialized.value, isFalse);
    });
  });

  group('the library of ten thousand books', () {
    late LeaseTracker leases;
    late DatabaseFolder folder;
    late LibraryTables db;
    late List<Author> authors;
    late List<Tag> tags;

    setUp(() async {
      leases = LeaseTracker();
      folder = DatabaseFolder('library');
      db = await initializeLibrary(leases: leases, database: await folder.open());
      authors = db.authors.all.insert([
        for (var index = 0; index < 500; index++)
          AuthorDraft(name: 'Author $index', address: LibrarySeed.addressIn('City ${index % 50}')),
      ]).orThrow();
      tags = db.tags.all.insert([for (var index = 0; index < 50; index++) TagDraft('tag $index')]).orThrow();
    });

    tearDown(() {
      leases.release();
      folder.delete();
    });

    List<BookDraft> drafts(int count) => [
      for (var index = 0; index < count; index++)
        BookDraft(
          title: 'Book $index',
          author: authors[index % authors.length],
          coauthor: index.isEven ? authors[(index + 1) % authors.length] : null,
          tags: [tags[index % tags.length], tags[(index * 7) % tags.length]],
          isbn: 'isbn $index',
          pages: index,
        ),
    ];

    test('a hundred thousand books with their relations and lists are '
        'written to the encrypted file in under 30 s', () {
      // Arrange
      final rows = drafts(100000);

      // Act
      final elapsed = time(() => db.books.all.insert(rows).orThrow());

      // Assert
      expect(elapsed, lessThan(const Duration(seconds: 30)));
      expect(db.books.all.count(), 100000);
    });

    test('a thousand finds of a book with its tags take under 1 s', () {
      // Arrange
      final ids = db.books.all.insert(drafts(1000)).orThrow().map((book) => book.id).toList();

      // Act
      final found = <Book>[];
      final elapsed = time(() {
        for (final id in ids) {
          found.add(db.books.key(id).get()!);
        }
      });

      // Assert
      expect(elapsed, lessThan(const Duration(seconds: 1)));
      expect(found.last.tags, hasLength(2));
    });

    test('a thousand counts and a thousand first rows by an index take '
        'under 2 s', () {
      // Arrange
      db.books.all.insert(drafts(10000)).orThrow();

      // Act
      var counted = 0;
      var firsts = 0;
      final elapsed = time(() {
        for (var index = 0; index < 1000; index++) {
          counted += db.authors.where((a) => a.name.eq('Author ${index % 500}')).count();
          if (db.books.where((b) => b.isbn.eq('isbn $index')).first() != null) {
            firsts++;
          }
        }
      });

      // Assert
      expect(elapsed, lessThan(const Duration(seconds: 2)));
      expect(counted, 1000);
      expect(firsts, 1000);
    });

    test('ten thousand books with their authors and tags are read in under '
        '3 s, and their pages of fifty in under 5 s', () {
      // Arrange
      db.books.all.insert(drafts(10000)).orThrow();

      // Act
      late List<Book> read;
      final all = time(() => read = db.books.all.get());
      var paged = 0;
      final pages = time(() {
        TablePageRequest? request = const TablePageRequest();
        while (request != null) {
          final page = db.books.all.page(request);
          paged += page.items.length;
          request = page.next;
        }
      });

      // Assert
      expect(all, lessThan(const Duration(seconds: 3)));
      expect(pages, lessThan(const Duration(seconds: 5)));
      expect(read, hasLength(10000));
      expect(paged, 10000);
    });

    test('a write read again by two hundred streams takes under 2 s, and a '
        'write of another table reads none of them again', () async {
      // Arrange
      db.books.all.insert(drafts(1000)).orThrow();
      final events = List.filled(200, 0);
      final subscriptions = [
        for (var index = 0; index < 200; index++)
          db.books.where((b) => b.pages.eq(index)).stream(isDistinct: false).listen((_) => events[index]++),
      ];
      await pumpEventQueue();

      // Act
      final stopwatch = Stopwatch()..start();
      db.authors.insert(AuthorDraft(name: 'New', address: LibrarySeed.addressIn('Here')));
      await pumpEventQueue();
      stopwatch.stop();
      final afterRelated = [...events];
      db.loans.insert(LoanDraft(isbn: 'isbn 1', at: DateTime.utc(2026)));
      await pumpEventQueue();

      // Assert
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(afterRelated, everyElement(2));
      expect(events, everyElement(2));
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    });
  });

  group('the settings of the connection', () {
    late LeaseTracker leases;

    setUp(() => leases = LeaseTracker());

    tearDown(() => leases.release());

    test('the page cache holds 4 MiB, twice the default of SQLite, so that a '
        'large import does not spill pages to the file', () async {
      // Arrange
      final db = await initializeLibrary(leases: leases);

      // Act
      final size = db.database.select('PRAGMA cache_size').single.values.single;

      // Assert
      expect(size, -4096);
    });
  });

  group('a raw key with @References', () {
    late LeaseTracker leases;

    setUp(() => leases = LeaseTracker());

    tearDown(() => leases.release());

    test('its column is indexed, as the column of a related row is, so that a '
        'delete of the row it names does not read the whole table', () async {
      // Arrange
      final stress = await initializeStress(leases: leases);

      // Act
      final indexed = {
        for (final index in stress.database.select("SELECT name FROM pragma_index_list('stress_leafs')"))
          for (final column in stress.database.select('SELECT name FROM pragma_index_info(?)', [index['name']]))
            column['name'] as String,
      };

      // Assert
      expect(indexed, containsAll(['node_id', 'held_by']));
    });

    test('deleting the rows they name beside twenty thousand rows stays '
        'under 2 s', () async {
      // Arrange
      final stress = await initializeStress(leases: leases);
      stress.nodes.all.insert([for (var index = 0; index < 2000; index++) Node(id: 'n$index')]).orThrow();
      stress.leafs.all.insert([
        for (var index = 0; index < 20000; index++) LeafDraft(nodeId: 'n${index % 1000}'),
      ]).orThrow();

      // Act
      final elapsed = time(() {
        for (var index = 1000; index < 1500; index++) {
          stress.nodes.keys(['n$index']).delete();
        }
      });

      // Assert
      expect(elapsed, lessThan(const Duration(seconds: 2)));
      expect(stress.nodes.all.count(), 1500);
    });
  });
}
