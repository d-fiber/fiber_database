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
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/tables/stress/node.dart';
import '../../support/tables/stress_bed.dart';
import 'ledger_bed.dart';
import 'tables/ledger/account.dart';
import 'tables/ledger/database.tables.g.dart';
import 'tables/ledger/post.dart';
import 'tables/ledger/topic.dart';

void main() {
  late LeaseTracker leases;
  late LedgerTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeLedger(leases);
  });

  tearDown(() => leases.release());

  Account ghost() =>
      Account(id: 404, handle: 'ghost', version: 1, createdAt: DateTime.utc(2000), updatedAt: DateTime.utc(2000));

  group('a related row that is not stored', () {
    test('a post of an account that is not stored keeps nothing, nor its '
        'list, nor its search', () {
      // Arrange
      final topic = topicOf(db: db, name: 'news');

      // Act
      final result = db.posts.insert(PostDraft(author: ghost(), body: 'zebra', topics: [topic]));

      // Assert
      expect((result as Rejected).conflict, WriteConflict.foreignKey);
      expect(rowsIn(db: db, table: 'ledger_posts'), 0);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 0);
      expect(db.posts.search('zebra').get(), isEmpty);
    });

    test('a post whose last topic is not stored keeps nothing', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final topic = topicOf(db: db, name: 'news');

      // Act
      final result = db.posts.insert(
        PostDraft(
          author: ann,
          body: 'b',
          topics: [
            topic,
            const Topic(id: 99, name: 'none'),
          ],
        ),
      );
      final next = postOf(db: db, author: ann, body: 'next');

      // Assert
      expect((result as Rejected).conflict, WriteConflict.foreignKey);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 0);
      expect(db.posts.all.get().single.body, 'next');
      expect(next.id, greaterThan(0));
    });

    test('a reference to a post that is not stored is rejected', () {
      // Act
      final result = db.accounts.insert(const AccountDraft(handle: 'ann', pinned: Ref<Post>(404)));

      // Assert
      expect((result as Rejected).conflict, WriteConflict.foreignKey);
    });

    test('a typed update that sets a related row that is not stored is '
        'rejected, the row unchanged', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final post = postOf(db: db, author: ann, body: 'b');

      // Act
      final result = db.posts.where((o) => o.id.eq(post.id)).update((o) => o.author(ghost()));

      // Assert
      expect((result as Rejected).conflict, WriteConflict.foreignKey);
      expect(db.posts.key(post.id).get()!.author.id, ann.id);
    });
  });

  group('lists', () {
    test('an update writes the list again in the same transaction, an item '
        'twice included', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final a = topicOf(db: db, name: 'a');
      final b = topicOf(db: db, name: 'b');
      final post = postOf(db: db, author: ann, body: 'p', topics: [a]);

      // Act
      db.posts.update(Post(id: post.id, author: ann, body: 'p', topics: [b, a, b])).orThrow();

      // Assert
      expect(db.posts.key(post.id).get()!.topics.map((topic) => topic.name).toList(), ['b', 'a', 'b']);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 3);
    });

    test('a topic still listed cannot be deleted, then can once no post '
        'lists it', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final topic = topicOf(db: db, name: 'a');
      final post = postOf(db: db, author: ann, body: 'p', topics: [topic]);

      // Act
      final refused = db.topics.key(topic.id).delete();
      db.posts.update(Post(id: post.id, author: ann, body: 'p')).orThrow();
      final accepted = db.topics.key(topic.id).delete();

      // Assert
      expect((refused as Rejected).conflict, WriteConflict.foreignKey);
      expect(accepted.orThrow(), 1);
    });

    test('a filtered delete on a list deletes the posts, their lists and '
        'their comments', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final hot = topicOf(db: db, name: 'hot');
      final cold = topicOf(db: db, name: 'cold');
      final first = postOf(db: db, author: ann, body: 'one', topics: [hot]);
      postOf(db: db, author: ann, body: 'two', topics: [cold]);
      db.comments.insert(CommentDraft(post: first, text: 'c')).orThrow();

      // Act
      final deleted = db.posts.where((o) => o.topics.any((t) => t.name.eq('hot'))).delete();

      // Assert
      expect(deleted.orThrow(), 1);
      expect(db.posts.all.get().single.body, 'two');
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 1);
      expect(rowsIn(db: db, table: 'ledger_comments'), 0);
    });

    test('a filtered update on a column of the related row writes only the '
        'posts of that author', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final bob = accountOf(db: db, handle: 'bob');
      postOf(db: db, author: ann, body: 'a');
      postOf(db: db, author: bob, body: 'b');

      // Act
      final updated = db.posts.where((o) => o.author.handle.eq('ann')).update((o) => o.body('edited'));

      // Assert
      expect(updated.orThrow(), 1);
      expect(db.posts.search('edited').get().single.author.handle, 'ann');
    });
  });

  group('cascades', () {
    test('a deleted post takes its comments and its list, and empties the '
        'pinned post of its author', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final topic = topicOf(db: db, name: 'a');
      final post = postOf(db: db, author: ann, body: 'p', topics: [topic]);
      db.accounts.update(ann.copyWith(pinned: () => post.ref)).orThrow();
      final comment = db.comments.insert(CommentDraft(post: post, text: 'c')).orThrow();
      db.comments.insert(CommentDraft(post: post, text: 'r', replyTo: comment.ref)).orThrow();

      // Act
      final deleted = db.posts.key(post.id).delete();

      // Assert
      expect(deleted.orThrow(), 1);
      expect(rowsIn(db: db, table: 'ledger_comments'), 0);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 0);
      expect(db.accounts.key(ann.id).get()!.pinned, isNull);
    });

    test('a deleted comment empties the replyTo of its answers', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final post = postOf(db: db, author: ann, body: 'p');
      final comment = db.comments.insert(CommentDraft(post: post, text: 'c')).orThrow();
      final answer = db.comments.insert(CommentDraft(post: post, text: 'r', replyTo: comment.ref)).orThrow();

      // Act
      db.comments.key(comment.id).delete().orThrow();

      // Assert
      expect(db.comments.key(answer.id).get()!.replyTo, isNull);
    });

    test('an account that pins its own post, purged, takes the post with '
        'it through the loop', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final post = postOf(db: db, author: ann, body: 'p');
      db.accounts.update(ann.copyWith(pinned: () => post.ref)).orThrow();

      // Act
      final purged = db.accounts.key(ann.id).purge();

      // Assert
      expect(purged.orThrow(), 1);
      expect(rowsIn(db: db, table: 'ledger_accounts'), 0);
      expect(rowsIn(db: db, table: 'ledger_posts'), 0);
    });

    test('a purge of the account removes the list rows of its posts '
        'and keeps the topics, restricted as they are', () {
      // Arrange
      final ann = accountOf(db: db, handle: 'ann');
      final topic = topicOf(db: db, name: 'a');
      postOf(db: db, author: ann, body: 'p', topics: [topic]);

      // Act
      final purged = db.accounts.key(ann.id).purge();

      // Assert
      expect(purged.orThrow(), 1);
      expect(rowsIn(db: db, table: 'ledger_posts_topics'), 0);
      expect(db.topics.key(topic.id).get(), isNotNull);
    });
  });

  group('self relations of many levels', () {
    late StressTables stress;

    setUp(() async => stress = await initializeStress(leases: leases));

    test('a chain of two hundred nodes is deleted from its root', () {
      // Arrange
      stress.nodes.insert(const Node(id: 'n0')).orThrow();
      for (var index = 1; index < 200; index++) {
        stress.nodes.insert(Node(id: 'n$index', parentId: 'n${index - 1}')).orThrow();
      }

      // Act
      final deleted = stress.nodes.keys(const ['n0']).delete();

      // Assert
      expect(deleted.orThrow(), 1);
      expect(stress.nodes.all.count(), 0);
    });

    test('a restricted leaf deep in the chain refuses the whole cascade, '
        'which keeps every node', () {
      // Arrange
      stress.nodes.insert(const Node(id: 'n0')).orThrow();
      for (var index = 1; index < 50; index++) {
        stress.nodes.insert(Node(id: 'n$index', parentId: 'n${index - 1}')).orThrow();
      }
      stress.leafs.insert(const LeafDraft(heldBy: 'n49')).orThrow();
      final loose = stress.leafs.insert(const LeafDraft(nodeId: 'n10')).orThrow();

      // Act
      final deleted = stress.nodes.keys(const ['n0']).delete();

      // Assert
      expect((deleted as Rejected).conflict, WriteConflict.foreignKey);
      expect(stress.nodes.all.count(), 50);
      expect(stress.leafs.key(loose.id).get()!.nodeId, 'n10');
    });

    test('a node made its own parent is stored, and deleted alone', () {
      // Arrange
      stress.nodes.insert(const Node(id: 'self', parentId: 'self')).orThrow();

      // Act
      final deleted = stress.nodes.keys(const ['self']).delete();

      // Assert
      expect(deleted.orThrow(), 1);
    });

    test('a loop of two nodes, written in one transaction, goes with the '
        'delete of either', () {
      // Arrange
      stress.transaction(() {
        stress.nodes.insert(const Node(id: 'a')).orThrow();
        stress.nodes.insert(const Node(id: 'b', parentId: 'a')).orThrow();
        stress.nodes.update(const Node(id: 'a', parentId: 'b')).orThrow();
      });

      // Act
      final deleted = stress.nodes.keys(const ['a']).delete();

      // Assert
      expect(deleted.orThrow(), 1);
      expect(stress.nodes.all.count(), 0);
    });
  });
}
