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
import 'ledger_bed.dart';
import 'tables/ledger/account.dart';
import 'tables/ledger/database.tables.g.dart';
import 'tables/ledger/ping.dart';

void main() {
  late LeaseTracker leases;
  late LedgerTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await openLedger(leases);
  });

  tearDown(() => leases.releaseAll());

  group('soft delete', () {
    test('a trashed row frees its unique value: a new row takes it, and '
        'the restore of the trashed one is then rejected, naming the field', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.delete(ann).orThrow();

      // Act
      final free = db.accounts.insert(const AccountDraft(handle: 'ann'));
      final restored = db.accounts.restore(ann.id);

      // Assert
      expect(free, isA<Written<Account>>());
      expect(restored, isA<Rejected<int>>());
      final rejected = restored as Rejected<int>;
      expect(rejected.conflict, WriteConflict.unique);
      expect(rejected.fields, [const FieldName('handle')]);
      expect(db.accounts.trashed.count(), 1);
    });

    test('a delete of a trashed row, and a restore of a live one, change '
        'nothing', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final bob = accountOf(db: db, handle: 'bob');
      db.accounts.delete(ann).orThrow();

      // Act
      final again = db.accounts.delete(ann);
      final live = db.accounts.restore(bob.id);
      final missing = db.accounts.restore(404);

      // Assert
      expect(again.orThrow(), 0);
      expect(live.orThrow(), 0);
      expect(missing.orThrow(), 0);
      expect(db.accounts.trashed.count(), 1);
    });

    test('a restored row comes back with its values, its version and its '
        'times as they were', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann', credits: 3);
      db.accounts.delete(ann).orThrow();

      // Act
      db.accounts.restore(ann.id).orThrow();

      // Assert
      final read = db.accounts.find(ann.id)!;
      expect(read.credits, 3);
      expect(read.version, ann.version);
      expect(read.updatedAt, ann.updatedAt);
    });

    test('updateByKey and a query update leave a trashed row alone', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.delete(ann).orThrow();

      // Act
      final byKey = db.accounts.updateByKey(key: ann.id, values: (o) => o.credits(5));
      final byQuery = db.accounts.where((o) => o.id.eq(ann.id)).update((o) => o.credits(5));

      // Assert
      expect(byKey.orThrow(), 0);
      expect(byQuery.orThrow(), 0);
      expect(db.accounts.trashed.first()!.credits, 0);
    });

    test('an update of the model of a trashed row leaves it alone, '
        'rejected as missing', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.delete(ann).orThrow();

      // Act
      final result = db.accounts.update(ann.copyWith(credits: 5));

      // Assert
      expect(result, isA<Rejected<int>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.missing));
      expect(db.accounts.trashed.first()!.credits, 0);
    });

    test('the trashed rows update and delete through trashed', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      accountOf(db: db, handle: 'bob');
      db.accounts.delete(ann).orThrow();

      // Act
      final updated = db.accounts.trashed.update((o) => o.credits(4));
      final deleted = db.accounts.trashed.delete();

      // Assert
      expect(updated.orThrow(), 1);
      expect(deleted.orThrow(), 1);
      expect(rowsIn(db: db, table: 'ledger_accounts'), 1);
    });

    test('an upsertBy by a unique field over a trashed row inserts a new '
        'live row, and the trashed one stays in the trash', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.delete(ann).orThrow();

      // Act
      final result = db.accounts.upsertBy(
        draft: const AccountDraft(handle: 'ann', credits: 7),
        onConflict: (o) => [o.handle],
      );

      // Assert
      final fresh = result.orThrow();
      expect(fresh.id, isNot(ann.id));
      expect(db.accounts.find(fresh.id)?.credits, 7);
      expect(db.accounts.trashed.count(), 1);
      expect(db.accounts.trashed.first()?.id, ann.id);
      expect(db.accounts.find(ann.id), isNull);
    });

    test('an upsert of the model of a trashed row brings it back, since the '
        'primary key is not partial', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      db.accounts.delete(ann).orThrow();

      // Act
      final result = db.accounts.upsert(ann.copyWith(credits: 2));

      // Assert
      expect(result, isA<Written<Account>>());
      expect(db.accounts.find(ann.id)?.credits, 2);
      expect(db.accounts.trashed.count(), 0);
    });

    test('a mergeBy by a unique field over a trashed row inserts a new '
        'live row rather than merging into the trash', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann', credits: 1);
      db.accounts.delete(ann).orThrow();

      // Act
      db.accounts
          .mergeBy(
            draft: const AccountDraft(handle: 'ann'),
            onConflict: (o) => [o.handle],
            onUpdate: (o) => o.incrementCredits(1),
          )
          .orThrow();

      // Assert
      final live = db.accounts.where((o) => o.handle.eq('ann')).first()!;
      expect(live.id, isNot(ann.id));
      expect(live.credits, 0);
      expect(db.accounts.trashed.first()?.credits, 1);
    });

    test('a soft delete does not cascade: the posts of a trashed account '
        'stay, and read their author', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final post = postOf(db: db, author: ann, body: 'hello');

      // Act
      db.accounts.delete(ann).orThrow();

      // Assert
      final read = db.posts.find(post.id);
      expect(read?.author.handle, 'ann');
      expect(db.accounts.postsOf(ann).count(), 1);
    });

    test('a purge cascades to the posts, their comments, their badges and '
        'their lists, and the search forgets them', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final topic = topicOf(db: db, name: 'news');
      final post = postOf(db: db, author: ann, body: 'zebra', topics: [topic]);
      db.comments.insert(CommentDraft(post: post, text: 'hi')).orThrow();
      db.badges.insert(BadgeDraft(account: ann, label: 'gold')).orThrow();
      db.accounts.delete(ann).orThrow();

      // Act
      final purged = db.accounts.purge(ann.id);

      // Assert
      expect(purged.orThrow(), 1);
      expect(rowsIn(db: db, table: 'ledger_posts'), 0);
      expect(rowsIn(db: db, table: 'ledger_comments'), 0);
      expect(rowsIn(db: db, table: 'ledger_badges'), 0);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 0);
      expect(db.posts.search('zebra').get(), isEmpty);
      expect(db.topics.find(topic.id), isNotNull);
    });

    test('a soft delete of ten thousand keys, then their restore', () {
      // Arrange
      final rows = db.accounts.insertAll([
        for (var index = 0; index < 10000; index++) AccountDraft(handle: 'a$index'),
      ]).orThrow();
      final keys = [for (final row in rows) row.id];

      // Act
      final deleted = db.accounts.deleteEach(keys);
      final trashed = db.accounts.trashed.count();
      var restored = 0;
      db.transaction(() {
        for (final key in keys) {
          restored += db.accounts.restore(key).orThrow();
        }
      });

      // Assert
      expect(deleted.orThrow(), 10000);
      expect(trashed, 10000);
      expect(restored, 10000);
      expect(db.accounts.all.count(), 10000);
    });
  });

  group('expiry', () {
    test('a row just inside the expiry is read, a row past it is not', () {
      // Arrange
      final young = db.pings.insert(const PingDraft(token: 'young')).orThrow();
      final old = db.pings.insert(const PingDraft(token: 'old')).orThrow();
      db.database.execute('UPDATE ledger_pings SET created_at = ? WHERE id = ?', [
        DateTime.now().subtract(const Duration(hours: 1, seconds: 1)).microsecondsSinceEpoch,
        old.id,
      ]);
      db.database.execute('UPDATE ledger_pings SET created_at = ? WHERE id = ?', [
        DateTime.now().subtract(const Duration(minutes: 59)).microsecondsSinceEpoch,
        young.id,
      ]);

      // Act
      final read = db.pings.all.get();

      // Assert
      expect([for (final ping in read) ping.token], ['young']);
      expect(db.pings.find(old.id), isNull);
      expect(rowsIn(db: db, table: 'ledger_pings'), 2);
    });

    test('an expired row still holds its unique value until it is purged', () {
      // Arrange
      db.pings.insert(const PingDraft(token: 't')).orThrow();
      age(db: db, table: 'ledger_pings', age: const Duration(hours: 2));

      // Act
      final taken = db.pings.insert(const PingDraft(token: 't'));
      final purged = db.pings.purgeExpired();
      final free = db.pings.insert(const PingDraft(token: 't'));

      // Assert
      expect((taken as Rejected).conflict, WriteConflict.unique);
      expect(purged, 1);
      expect(free, isA<Written<Ping>>());
    });

    test('updateByKey leaves an expired row alone, and an update of its '
        'model is rejected as missing', () {
      // Arrange
      final ping = db.pings.insert(const PingDraft(token: 't')).orThrow();
      age(db: db, table: 'ledger_pings', age: const Duration(hours: 2));

      // Act
      final byKey = db.pings.updateByKey(key: ping.id, values: (o) => o.hits(3));
      final byModel = db.pings.update(ping.copyWith(hits: 4));

      // Assert
      expect(byKey.orThrow(), 0);
      expect(byModel, isA<Rejected<int>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.missing));
    });

    test('an upsertBy over an expired row starts it again, with its key and '
        'the time of this write', () {
      // Arrange
      final ping = db.pings.insert(const PingDraft(token: 't')).orThrow();
      age(db: db, table: 'ledger_pings', age: const Duration(hours: 2));

      // Act
      final result = db.pings.upsertBy(
        draft: const PingDraft(token: 't', hits: 9),
        onConflict: (o) => [o.token],
      );

      // Assert
      expect(result, isA<Written<Ping>>());
      final read = db.pings.all.get();
      expect(read, hasLength(1));
      expect(read.single.hits, 9);
      expect(read.single.id, ping.id);
      expect(read.single.createdAt.isAfter(ping.createdAt), isTrue);
    });

    test('a mergeBy over an expired row counts again from the draft, and '
        'over a live row adds to it', () {
      // Arrange
      db.pings.insert(const PingDraft(token: 't', hits: 50)).orThrow();
      age(db: db, table: 'ledger_pings', age: const Duration(hours: 2));

      // Act
      db.pings
          .mergeBy(
            draft: const PingDraft(token: 't', hits: 1),
            onConflict: (o) => [o.token],
            onUpdate: (o) => o.incrementHits(1),
          )
          .orThrow();
      final revived = db.pings.all.get();
      db.pings
          .mergeBy(
            draft: const PingDraft(token: 't', hits: 1),
            onConflict: (o) => [o.token],
            onUpdate: (o) => o.incrementHits(1),
          )
          .orThrow();

      // Assert
      expect(revived.single.hits, 1);
      expect(db.pings.all.first()!.hits, 2);
    });

    test('a write within a day of the last purge leaves the expired rows '
        'stored, hidden from the reads', () {
      // Arrange
      db.pings.insert(const PingDraft(token: 'a')).orThrow();
      age(db: db, table: 'ledger_pings', age: const Duration(hours: 2));

      // Act
      db.pings.insert(const PingDraft(token: 'b')).orThrow();

      // Assert
      expect(rowsIn(db: db, table: 'ledger_pings'), 2);
      expect(db.pings.all.count(), 1);
    });
  });
}
