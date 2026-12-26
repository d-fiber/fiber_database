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
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library_bed.dart';
import '../../support/tables/library_seed.dart';

/// Measures, printed for the documentation: the identity map of one read, and the
/// cost of the comparison that makes a stream distinct.
void main() {
  late LeaseTracker leases;
  late LibraryTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeLibrary(leases: leases);
    final authors = [
      for (var index = 0; index < 500; index++)
        db.authors.insert(AuthorDraft(name: 'Author $index', address: LibrarySeed.addressIn('City $index'))).orThrow(),
    ];
    final tags = [for (var index = 0; index < 20; index++) db.tags.insert(TagDraft('tag $index')).orThrow()];
    db.books.all.insert([
      for (var index = 0; index < 10000; index++)
        BookDraft(
          title: 'Book $index',
          author: authors[index % authors.length],
          tags: [tags[index % tags.length]],
          isbn: 'isbn $index',
          pages: index,
        ),
    ]).orThrow();
  });

  tearDown(() => leases.release());

  test('ten thousand books of five hundred authors build each author once '
      'per read', () {
    // Arrange
    db.books.all.get();
    final times = <int>[];
    var books = const <Book>[];

    // Act
    for (var run = 0; run < 7; run++) {
      final stopwatch = Stopwatch()..start();
      books = db.books.all.get();
      times.add(stopwatch.elapsedMicroseconds);
    }
    final before = ProcessInfo.currentRss;
    final kept = [for (var run = 0; run < 20; run++) db.books.all.get()];
    final grown = ProcessInfo.currentRss - before;
    final authors = Set<Author>.identity()..addAll(books.map((book) => book.author).toList());

    // Assert
    expect(kept, hasLength(20));
    times.sort();
    stdout.writeln(
      'identity map: read of 10000 books ${times[3] ~/ 1000} ms (median), '
      '${authors.length} Author objects, about '
      '${grown ~/ kept.length ~/ 1024} KiB kept per read',
    );
    expect(authors.length, 500);
  });

  test('a stream compares ten thousand rows quickly enough to stay '
      'distinct', () async {
    // Arrange
    Future<int> perChange(Stream<List<Book>> stream) async {
      final subscription = stream.listen((_) {});
      await pumpEventQueue();
      final stopwatch = Stopwatch()..start();
      for (var run = 0; run < 10; run++) {
        db.tags.insert(TagDraft('tag ${stream.hashCode} $run'));
        await pumpEventQueue();
      }
      stopwatch.stop();
      await subscription.cancel();
      return stopwatch.elapsedMicroseconds ~/ 10;
    }

    // Act
    final every = await perChange(db.books.all.stream(isDistinct: false));
    final distinct = await perChange(db.books.all.stream());
    final everyAgain = await perChange(db.books.all.stream(isDistinct: false));
    final distinctAgain = await perChange(db.books.all.stream());

    // Assert
    final plain = (every + everyAgain) ~/ 2;
    final compared = (distinct + distinctAgain) ~/ 2;
    stdout.writeln(
      'stream of 10000 books, per change: ${plain ~/ 1000} ms without '
      'isDistinct, ${compared ~/ 1000} ms with it (read, record and compare)',
    );
    expect(compared, lessThan(plain * 3));
  });
}
