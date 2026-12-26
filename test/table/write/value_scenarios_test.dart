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
import '../../support/tables/catalog/genre.dart';
import '../../support/tables/catalog/novel.dart';
import '../../support/tables/catalog/price.dart';
import '../../support/tables/catalog/writer.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  group('defaults', () {
    test('a draft that leaves a field out takes its default, and the '
        'database too', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');

      // Act
      final novel = db.novels.insert(NovelDraft(title: 'x', writer: writer)).orThrow();
      db.database.execute('INSERT INTO catalog_novels (title, writer_id) VALUES (?, ?)', ['raw', writer.id]);
      final raw = db.novels.where((o) => o.title.eq('raw')).one()!;

      // Assert
      expect(writer.stars, 0);
      expect(novel.pages, 100);
      expect(raw.pages, 100);
      expect(raw.genre, Genre.novel);
    });
  });

  group('times and versions', () {
    test('an insert sets the time of the insert and version 1', () {
      // Arrange
      final before = DateTime.now();

      // Act
      final writer = writerOf(db: db, name: 'Hugo');

      // Assert
      expect(writer.version, 1);
      expect(writer.createdAt.isUtc, isTrue);
      expect(writer.createdAt.isBefore(before.subtract(const Duration(seconds: 1))), isFalse);
      expect(writer.updatedAt, writer.createdAt);
    });

    test('an update keeps the time of the insert, sets the time of the '
        'write and increments the version', () async {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');
      await Future<void>.delayed(const Duration(milliseconds: 2));

      // Act
      db.writers.update(writer.copyWith(name: 'Victor Hugo')).orThrow();
      final stored = db.writers.key(writer.id).get()!;

      // Assert
      expect(stored.name, 'Victor Hugo');
      expect(stored.createdAt, writer.createdAt);
      expect(stored.updatedAt.isAfter(writer.updatedAt), isTrue);
      expect(stored.version, 2);
    });

    test('a stale update or save is rejected and changes nothing', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');
      db.writers.update(writer.copyWith(name: 'first')).orThrow();

      // Act
      final update = db.writers.update(writer.copyWith(name: 'second'));
      final upsert = db.writers.save(writer.copyWith(name: 'third'));

      // Assert
      expect((update as Rejected<int>).conflict, WriteConflict.stale);
      expect((upsert as Rejected<Writer>).conflict, WriteConflict.stale);
      expect(db.writers.key(writer.id).get()?.name, 'first');
    });

    test('a save of the current version writes and increments it', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');

      // Act
      final stored = db.writers.save(writer.copyWith(name: 'Victor Hugo')).orThrow();

      // Assert
      expect(stored.version, 2);
      expect(stored.createdAt, writer.createdAt);
    });

    test('an update of a query increments the version and sets the time', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');

      // Act
      db.writers.where((o) => o.id.eq(writer.id)).update((o) => o.name('V. Hugo')).orThrow();
      final stored = db.writers.key(writer.id).get()!;

      // Assert
      expect(stored.version, 2);
      expect(stored.updatedAt.isBefore(writer.updatedAt), isFalse);
    });

    test('an update of a row that does not exist is rejected as missing', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');
      db.writers.key(writer.id).delete().orThrow();

      // Act
      final result = db.writers.update(writer);

      // Assert
      expect(result, isA<Rejected<int>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.missing));
    });
  });

  group('converters', () {
    test('a Uri and a Price come back as written, and are compared', () {
      // Arrange
      final writer = db.writers
          .insert(WriterDraft(name: 'Hugo', homepage: Uri.parse('https://hugo.fr/a?b=c')))
          .orThrow();
      const price = Price(cents: 1250, currency: Currency.eur);

      // Act
      final novel = db.novels.insert(NovelDraft(title: 'x', writer: writer, price: price)).orThrow();
      final read = db.novels.key(novel.id).get()!;
      final priced = db.novels.where((o) => o.price.eq(price)).get();
      final stored = db.database.select('SELECT price FROM catalog_novels');

      // Assert
      expect(db.writers.key(writer.id).get()?.homepage, Uri.parse('https://hugo.fr/a?b=c'));
      expect(read.price, price);
      expect(priced, hasLength(1));
      expect(stored.single['price'], 'EUR:1250');
    });

    test('a price of a currency that is gone throws an unknown value', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: writer, title: 'x');
      db.database.execute("UPDATE catalog_novels SET price = 'XXX:1'");

      // Act
      List<Object> read() => db.novels.all.get();

      // Assert
      expect(read, throwsA(isA<DatabaseUnknownValueError>()));
    });
  });

  group('enums by index', () {
    test('an enum by index is stored as its index and compared', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');

      // Act
      db.novels.insert(NovelDraft(title: 'p', writer: writer, genre: Genre.poem)).orThrow();
      final stored = db.database.select('SELECT genre FROM catalog_novels');
      final poems = db.novels.where((o) => o.genre.eq(Genre.poem)).get();

      // Assert
      expect(stored.single['genre'], 2);
      expect(poems.single.genre, Genre.poem);
    });

    test('an index past the values of the enum throws an unknown value', () {
      // Arrange
      novelOf(
        db: db,
        writer: writerOf(db: db, name: 'Hugo'),
        title: 'x',
      );
      db.database.execute('UPDATE catalog_novels SET genre = 9');

      // Act
      List<Object> read() => db.novels.all.get();

      // Assert
      expect(read, throwsA(isA<DatabaseUnknownValueError>()));
    });
  });

  group('validation', () {
    test('a text too long is rejected with its field and its rule, and no '
        'statement runs', () {
      // Arrange
      final name = 'x' * 41;

      // Act
      final result = db.writers.insert(WriterDraft(name: name));

      // Assert
      final rejected = result as Rejected<Writer>;
      expect(rejected.conflict, WriteConflict.invalid);
      expect(rejected.violation?.field, const FieldName('name'));
      expect(rejected.violation?.rule, const TextLength(min: 1, max: 40));
      expect('${rejected.violation}', 'name must be from 1 to 40 characters');
      expect(db.writers.all.count(), 0);
      expect(
        result.orThrow,
        throwsA(
          isA<DatabaseWriteRejectedError>().having(
            (error) => error.message,
            'message',
            contains('name must be from 1 to 40 characters'),
          ),
        ),
      );
    });

    test('a number out of its range and a text that does not match are '
        'rejected on every write', () {
      // Arrange
      final writer = writerOf(db: db, name: 'Hugo');

      // Act
      final update = db.writers.update(writer.copyWith(stars: 9));
      final upsert = db.writers.save(writer.copyWith(stars: -1));
      final query = db.writers.where((o) => o.id.eq(writer.id)).update((o) => o.stars(6));
      final isbn = db.novels.insert(NovelDraft(title: 'x', writer: writer, isbn: 'not an isbn'));
      final good = db.novels.insert(NovelDraft(title: 'y', writer: writer, isbn: '978-2-07-036024-5'));

      // Assert
      expect((update as Rejected<int>).violation?.rule, const Range(min: 0, max: 5));
      expect((upsert as Rejected<Writer>).conflict, WriteConflict.invalid);
      expect((query as Rejected<int>).violation?.field, const FieldName('stars'));
      expect((isbn as Rejected<Novel>).violation?.rule, isA<Matches>());
      expect(good.isWritten, isTrue);
      expect(db.writers.key(writer.id).get()?.stars, 0);
    });

    test('the rules accept null and the bounds themselves', () {
      // Arrange
      const length = TextLength(min: 1, max: 3);
      const range = Range(min: 0, max: 5);
      const matches = Matches('[a-z]+');

      // Act
      final results = [
        length.accepts('a'),
        length.accepts('abc'),
        length.accepts('é😀b'),
        range.accepts(0),
        range.accepts(5.0),
        matches.accepts('abc'),
        matches.accepts('abc1'),
        length.accepts(''),
      ];

      // Assert
      expect(results, [true, true, true, true, true, true, false, false]);
    });
  });
}
