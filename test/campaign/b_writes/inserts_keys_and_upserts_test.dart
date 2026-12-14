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
import '../../support/tables/library/address.dart';
import '../../support/tables/library/author.dart';
import '../../support/tables/library/book.dart';
import '../../support/tables/library/database.tables.g.dart';
import '../../support/tables/library/geo.dart';
import '../../support/tables/library/tag.dart';
import '../../support/tables/library_bed.dart';
import 'ledger_bed.dart';
import 'tables/ledger/account.dart';
import 'tables/ledger/database.tables.g.dart';
import 'tables/ledger/slot.dart';

void main() {
  late LeaseTracker leases;
  late LedgerTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await openLedger(leases);
  });

  tearDown(() => leases.releaseAll());

  group('insertAll', () {
    test('of one draft answers one row', () {
      // Act
      final rows = db.accounts.insertAll(const [AccountDraft(handle: 'a')]);

      // Assert
      expect(rows.orThrow().single.handle, 'a');
    });

    test('of ten thousand drafts answers them in order, with growing keys', () {
      // Act
      final rows = db.accounts.insertAll([
        for (var index = 0; index < 10000; index++) AccountDraft(handle: 'a$index'),
      ]).orThrow();

      // Assert
      expect(rows, hasLength(10000));
      expect(rows.last.handle, 'a9999');
      for (var index = 1; index < rows.length; index++) {
        expect(rows[index].id, greaterThan(rows[index - 1].id));
      }
      expect(db.accounts.all.count(), 10000);
    });

    test('keeps nothing when a draft in the middle breaks a rule, and runs '
        'no statement', () {
      // Act
      final result = db.accounts.insertAll([
        for (var index = 0; index < 10000; index++) AccountDraft(handle: 'a$index', credits: index == 5000 ? 11 : 0),
      ]);
      final next = accountOf(db: db, handle: 'next');

      // Assert
      expect((result as Rejected).conflict, WriteConflict.invalid);
      expect(db.accounts.all.count(), 1);
      expect(next.id, 1);
    });

    test('keeps nothing when a draft in the middle repeats a unique value of '
        'the same batch', () {
      // Act
      final result = db.accounts.insertAll([
        for (var index = 0; index < 10000; index++) AccountDraft(handle: index == 7000 ? 'a3' : 'a$index'),
      ]);

      // Assert
      expect((result as Rejected).conflict, WriteConflict.unique);
      expect(rowsIn(db: db, table: 'ledger_accounts'), 0);
    });

    test('rejected inside a transaction undoes only its own rows', () {
      // Arrange
      late WriteResult<List<Account>> result;

      // Act
      db.transaction(() {
        accountOf(db: db, handle: 'kept');
        result = db.accounts.insertAll(const [AccountDraft(handle: 'x'), AccountDraft(handle: 'kept')]);
        accountOf(db: db, handle: 'after');
      });

      // Assert
      expect(result, isA<Rejected<List<Account>>>());
      expect([for (final row in db.accounts.order(column: (o) => o.id).get()) row.handle], ['kept', 'after']);
    });
  });

  group('generated keys', () {
    test('the ULIDs of one batch, given in the same millisecond, sort in '
        'the order of the inserts', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');

      // Act
      final badges = db.badges.insertAll([
        for (var index = 0; index < 1000; index++) BadgeDraft(account: ann, label: 'b$index'),
      ]).orThrow();

      // Assert
      final ids = [for (final badge in badges) badge.id];
      expect(ids.toSet(), hasLength(1000));
      expect([...ids]..sort(), ids);
      expect(
        [for (final badge in db.badges.order(column: (o) => o.id).get()) badge.label],
        [for (final badge in badges) badge.label],
      );
    });

    test('the ULIDs of single inserts in a tight loop sort in order', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');

      // Act
      final ids = [
        for (var index = 0; index < 500; index++)
          db.badges.insert(BadgeDraft(account: ann, label: 'b$index')).orThrow().id,
      ];

      // Assert
      expect([...ids]..sort(), ids);
    });

    test('a default of now and a default value fill a draft that leaves '
        'them out, a given time is kept', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final before = DateTime.now();
      final given = DateTime.utc(2001, 2, 3);

      // Act
      final now = db.badges.insert(BadgeDraft(account: ann, label: 'a')).orThrow();
      final kept = db.badges.insert(BadgeDraft(account: ann, label: 'b', awardedAt: given, weight: 4)).orThrow();

      // Assert
      expect(now.weight, 1);
      expect(now.awardedAt.isBefore(before.subtract(const Duration(seconds: 1))), isFalse);
      expect(db.badges.find(now.id)!.awardedAt, now.awardedAt);
      expect(kept.awardedAt, given);
      expect(db.badges.find(kept.id)!.weight, 4);
    });
  });

  group('versions and times', () {
    test('an insert sets version 1 and both times to the same instant', () {
      // Act
      final ann = accountOf(db: db, handle: 'ann');

      // Assert
      expect(ann.version, 1);
      expect(ann.createdAt, ann.updatedAt);
      expect(db.accounts.find(ann.id)!.createdAt, ann.createdAt);
    });

    test('every write by key raises the version once and moves the time of '
        'the update, never the time of the insert', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');

      // Act
      db.accounts.update(ann.copyWith(credits: 1)).orThrow();
      db.accounts.updateByKey(key: ann.id, values: (o) => o.credits(2)).orThrow();
      db.accounts.where((o) => o.id.eq(ann.id)).update((o) => o.credits(3)).orThrow();
      db.accounts
          .upsertBy(
            draft: const AccountDraft(handle: 'ann', credits: 4),
            onConflict: (o) => [o.handle],
          )
          .orThrow();
      db.accounts
          .mergeBy(
            draft: const AccountDraft(handle: 'ann'),
            onConflict: (o) => [o.handle],
            onUpdate: (o) => o.incrementCredits(1),
          )
          .orThrow();
      final read = db.accounts.find(ann.id)!;
      db.accounts.upsert(read.copyWith(credits: 6)).orThrow();

      // Assert
      final last = db.accounts.find(ann.id)!;
      expect(last.version, 7);
      expect(last.credits, 6);
      expect(last.createdAt, ann.createdAt);
      expect(last.updatedAt.isBefore(ann.updatedAt), isFalse);
    });

    test('a stale model is rejected by update and upsert, and the row '
        'keeps what the newer write stored', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.updateByKey(key: ann.id, values: (o) => o.credits(5)).orThrow();

      // Act
      final updated = db.accounts.update(ann.copyWith(credits: 1));
      final upserted = db.accounts.upsert(ann.copyWith(credits: 1));

      // Assert
      expect((updated as Rejected).conflict, WriteConflict.stale);
      expect((upserted as Rejected).conflict, WriteConflict.stale);
      expect(db.accounts.find(ann.id)!.credits, 5);
    });

    test('updateByKey and a query update do not check the version: they '
        'write over any version and raise it', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.update(ann.copyWith(credits: 1)).orThrow();

      // Act
      final result = db.accounts.updateByKey(key: ann.id, values: (o) => o.credits(2));

      // Assert
      expect(result.orThrow(), 1);
      expect(db.accounts.find(ann.id)!.version, 3);
    });

    test('an upsert of a model the table does not hold stores its version '
        'and its time of insert as the model holds them', () {
      // Arrange
      final model = Account(
        id: 77,
        handle: 'new',
        version: 9,
        createdAt: DateTime.utc(2000),
        updatedAt: DateTime.utc(2000),
      );

      // Act
      final stored = db.accounts.upsert(model).orThrow();

      // Assert
      final read = db.accounts.find(77)!;
      expect(stored.version, 9);
      expect(read.version, 9);
      expect(read.createdAt, DateTime.utc(2000));
      expect(read.updatedAt.isAfter(DateTime.utc(2000)), isTrue);
    });
  });

  group('writes of a missing row', () {
    test('an update of a model whose row is gone is rejected as missing, '
        'which orThrow throws', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.purge(ann.id).orThrow();

      // Act
      final result = db.accounts.update(ann.copyWith(credits: 1));

      // Assert
      expect(result, isA<Rejected<int>>());
      expect((result as Rejected<int>).conflict, WriteConflict.missing);
      expect(result.orThrow, throwsA(isA<DatabaseWriteRejectedError>()));
    });

    test('updateByKey, a filtered update and deleteEach of unknown keys '
        'answer 0', () {
      // Act
      final byKey = db.accounts.updateByKey(key: 9, values: (o) => o.credits(1));
      final byQuery = db.accounts.where((o) => o.id.eq(9)).update((o) => o.credits(1));
      final deleted = db.accounts.deleteEach(const [9, 10, 11]);
      final none = db.accounts.deleteEach(const []);
      final purged = db.accounts.purge(9);

      // Assert
      expect(byKey.orThrow(), 0);
      expect(byQuery.orThrow(), 0);
      expect(deleted.orThrow(), 0);
      expect(none.orThrow(), 0);
      expect(purged.orThrow(), 0);
    });
  });

  group('upsertBy and mergeBy', () {
    test('a column that no unique index covers alone throws, and so does a '
        'unique column with another', () {
      // Act and assert
      expect(
        () => db.accounts.upsertBy(
          draft: const AccountDraft(handle: 'a'),
          onConflict: (o) => [o.credits],
        ),
        throwsA(isA<DatabaseNotUniqueError>()),
      );
      expect(
        () => db.accounts.upsertBy(
          draft: const AccountDraft(handle: 'a'),
          onConflict: (o) => [o.handle, o.credits],
        ),
        throwsA(isA<DatabaseNotUniqueError>()),
      );
      expect(
        () => db.accounts.mergeBy(
          draft: const AccountDraft(handle: 'a'),
          onConflict: (o) => [o.credits],
          onUpdate: (o) => o.incrementCredits(1),
        ),
        throwsA(isA<DatabaseNotUniqueError>()),
      );
      expect(db.accounts.all.count(), 0);
    });

    test('a unique group of a related row and a text, in either order, '
        'keeps the ULID of the row it replaces', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final first = db.badges.insert(BadgeDraft(account: ann, label: 'gold')).orThrow();

      // Act
      final second = db.badges
          .upsertBy(
            draft: BadgeDraft(account: ann, label: 'gold', weight: 5),
            onConflict: (o) => [o.label, o.account.id],
          )
          .orThrow();

      // Assert
      expect(second.id, first.id);
      expect(db.badges.all.count(), 1);
      expect(db.badges.find(first.id)!.weight, 5);
    });

    test('mergeBy of a composite key counts up, and the first write inserts '
        'the draft', () {
      // Arrange
      final draft = Slot(device: 'd', slot: 2, level: 5, updatedAt: DateTime.utc(2000));

      // Act
      final inserted = db.slots.mergeBy(
        draft: draft,
        onConflict: (o) => [o.device, o.slot],
        onUpdate: (o) => o.incrementLevel(3),
      );
      final merged = db.slots.mergeBy(
        draft: draft,
        onConflict: (o) => [o.slot, o.device],
        onUpdate: (o) => o.incrementLevel(3),
      );

      // Assert
      expect(inserted.orThrow(), 1);
      expect(merged.orThrow(), 1);
      expect(db.slots.find(const SlotKey(device: 'd', slot: 2))!.level, 8);
    });

    test('a related row that is not stored is rejected as a foreign key, and '
        'nothing is written', () {
      // Arrange
      final ghost = Account(
        id: 404,
        handle: 'ghost',
        version: 1,
        createdAt: DateTime.utc(2000),
        updatedAt: DateTime.utc(2000),
      );

      // Act
      final upserted = db.badges.upsertBy(
        draft: BadgeDraft(account: ghost, label: 'x'),
        onConflict: (o) => [o.account.id, o.label],
      );
      final merged = db.badges.mergeBy(
        draft: BadgeDraft(account: ghost, label: 'x'),
        onConflict: (o) => [o.account.id, o.label],
        onUpdate: (o) => o.incrementWeight(1),
      );

      // Assert
      expect((upserted as Rejected).conflict, WriteConflict.foreignKey);
      expect((merged as Rejected).conflict, WriteConflict.foreignKey);
      expect(rowsIn(db: db, table: 'ledger_badges'), 0);
    });
  });

  group('upsertBy of a model with a list', () {
    late LibraryTables library;
    late Author author;
    late Tag novel;
    late Tag poem;

    setUp(() async {
      library = await openLibrary(leases: leases);
      author = library.authors
          .insert(
            const AuthorDraft(
              name: 'Hugo',
              address: Address(street: 's', city: 'Paris', geo: Geo(lat: 0, lng: 0)),
            ),
          )
          .orThrow();
      novel = library.tags.insert(const TagDraft('novel')).orThrow();
      poem = library.tags.insert(const TagDraft('poem')).orThrow();
    });

    test('writes the list of the draft over the list stored', () {
      // Arrange
      final book = library.books.insert(BookDraft(title: 'A', author: author, isbn: '1', tags: [novel])).orThrow();

      // Act
      library.books
          .upsertBy(
            draft: BookDraft(title: 'B', author: author, isbn: '1', tags: [poem, novel]),
            onConflict: (o) => [o.isbn],
          )
          .orThrow();

      // Assert
      final read = library.books.find(book.id)!;
      expect(read.title, 'B');
      expect([for (final tag in read.tags) tag.label], ['poem', 'novel']);
    });

    test('with a tag that is not stored, keeps the row and its list as they '
        'were', () {
      // Arrange
      final book = library.books.insert(BookDraft(title: 'A', author: author, isbn: '1', tags: [novel])).orThrow();
      const ghost = Tag(id: 404, label: 'ghost');

      // Act
      final result = library.books.upsertBy(
        draft: BookDraft(title: 'B', author: author, isbn: '1', tags: [poem, ghost]),
        onConflict: (o) => [o.isbn],
      );

      // Assert
      expect((result as Rejected).conflict, WriteConflict.foreignKey);
      final read = library.books.find(book.id)!;
      expect(read.title, 'A');
      expect([for (final tag in read.tags) tag.label], ['novel']);
    });

    test('mergeBy writes no list, even for a new row', () {
      // Act
      library.books
          .mergeBy(
            draft: BookDraft(title: 'A', author: author, isbn: '9', tags: [novel]),
            onConflict: (o) => [o.isbn],
            onUpdate: (o) => o.incrementPages(1),
          )
          .orThrow();

      // Assert
      expect(library.books.where((o) => o.isbn.eq('9')).one()!.tags, isEmpty);
    });

    test('an update of a model whose list names a tag that is not stored '
        'keeps the row and its list', () {
      // Arrange
      final book = library.books.insert(BookDraft(title: 'A', author: author, tags: [novel])).orThrow();
      const ghost = Tag(id: 404, label: 'ghost');

      // Act
      final result = library.books.update(Book(id: book.id, title: 'B', author: author, tags: const [ghost]));

      // Assert
      expect((result as Rejected).conflict, WriteConflict.foreignKey);
      final read = library.books.find(book.id)!;
      expect(read.title, 'A');
      expect(read.tags.single.label, 'novel');
    });
  });

  group('composite keys without row id', () {
    test('find, update, upsert and deleteEach take the key class', () {
      // Arrange
      final at = DateTime.utc(2000);
      db.slots.insert(Slot(device: 'd', slot: 1, updatedAt: at)).orThrow();
      db.slots.insert(Slot(device: 'd', slot: 2, updatedAt: at)).orThrow();

      // Act
      final updated = db.slots.update(Slot(device: 'd', slot: 1, level: 3, updatedAt: at));
      final upserted = db.slots.upsert(Slot(device: 'e', slot: 1, updatedAt: at));
      final taken = db.slots.insert(Slot(device: 'd', slot: 2, updatedAt: at));
      final deleted = db.slots.deleteEach(const [SlotKey(device: 'd', slot: 2), SlotKey(device: 'x', slot: 2)]);

      // Assert
      expect(updated.orThrow(), 1);
      expect(upserted, isA<Written<Slot>>());
      expect((taken as Rejected).conflict, WriteConflict.primaryKey);
      expect(deleted.orThrow(), 1);
      expect(db.slots.find(const SlotKey(device: 'd', slot: 1))!.level, 3);
      expect(db.slots.all.count(), 2);
    });

    test('deleteEach of ten thousand keys of two columns deletes them all, '
        'in chunks, all or none', () {
      // Arrange
      final at = DateTime.utc(2000);
      db.slots.insertAll([
        for (var index = 0; index < 10000; index++) Slot(device: 'd${index % 7}', slot: index, updatedAt: at),
      ]).orThrow();

      // Act
      final deleted = db.slots.deleteEach([
        for (var index = 0; index < 10000; index++) SlotKey(device: 'd${index % 7}', slot: index),
        const SlotKey(device: 'none', slot: 1),
      ]);

      // Assert
      expect(deleted.orThrow(), 10000);
      expect(db.slots.all.count(), 0);
    });
  });
}
