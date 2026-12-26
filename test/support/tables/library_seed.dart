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

import '../scenario_support.dart';
import 'library/address.dart';
import 'library/author.dart';
import 'library/book.dart';
import 'library/country.dart';
import 'library/database.tables.g.dart';
import 'library/geo.dart';
import 'library/tag.dart';
import 'library_bed.dart';

/// The rows a scenario of the library starts from: two countries, three
/// authors, three tags and four books.
final class LibrarySeed {
  /// The tables.
  final LibraryTables db;

  /// The leases of the test.
  final LeaseTracker leases;

  /// France.
  late final Country france;

  /// Victor Hugo, in Paris.
  late final Author hugo;

  /// George Sand, in Nohant.
  late final Author sand;

  /// An author with no country.
  late final Author anonymous;

  /// The tags novel, poetry and classic.
  late final Tag novel;

  /// The tag poetry.
  late final Tag poetry;

  /// The tag classic.
  late final Tag classic;

  /// Les Misérables, by Hugo, tagged novel and classic.
  late final Book miserables;

  /// Notre-Dame de Paris, by Hugo with Sand, tagged novel.
  late final Book notreDame;

  /// Les Contemplations, by Hugo, tagged poetry.
  late final Book contemplations;

  /// Indiana, by Sand, with no tag.
  late final Book indiana;

  LibrarySeed._({required this.db, required this.leases});

  /// Sets up the library on a new database in memory and writes the rows.
  static Future<LibrarySeed> seed(LeaseTracker leases) async {
    final seed = LibrarySeed._(
      db: await initializeLibrary(leases: leases),
      leases: leases,
    );
    seed._write();
    return seed;
  }

  /// An address in [city].
  static Address addressIn(String city) => Address(street: '1 rue $city', city: city, geo: const Geo(lat: 1, lng: 2));

  void _write() {
    france = db.countries.insert(const Country(id: 'fr', name: 'France')).orThrow();
    db.countries.insert(const Country(id: 'be', name: 'Belgique'));
    hugo = db.authors.insert(AuthorDraft(name: 'Victor Hugo', address: addressIn('Paris'), country: france)).orThrow();
    sand = db.authors.insert(AuthorDraft(name: 'George Sand', address: addressIn('Nohant'), country: france)).orThrow();
    anonymous = db.authors.insert(AuthorDraft(name: 'Anonymous', address: addressIn('Nowhere'))).orThrow();
    novel = db.tags.insert(const TagDraft('novel')).orThrow();
    poetry = db.tags.insert(const TagDraft('poetry')).orThrow();
    classic = db.tags.insert(const TagDraft('classic')).orThrow();
    miserables = db.books
        .insert(BookDraft(title: 'Les Misérables', author: hugo, tags: [novel, classic], isbn: '111', pages: 1900))
        .orThrow();
    notreDame = db.books
        .insert(
          BookDraft(title: 'Notre-Dame de Paris', author: hugo, coauthor: sand, tags: [novel], isbn: '222', pages: 940),
        )
        .orThrow();
    contemplations = db.books
        .insert(BookDraft(title: 'Les Contemplations', author: hugo, tags: [poetry], pages: 400))
        .orThrow();
    indiana = db.books.insert(BookDraft(title: 'Indiana', author: sand, isbn: '444')).orThrow();
  }
}
