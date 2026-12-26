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

import '../../support/scenario_support.dart';
import 'tables/ledger/account.dart';
import 'tables/ledger/database.tables.g.dart';
import 'tables/ledger/post.dart';
import 'tables/ledger/topic.dart';

/// Sets up the tables of the module `ledger` in memory, the lease kept by
/// [leases].
Future<LedgerTables> initializeLedger(LeaseTracker leases) async {
  final tables = LedgerTables();
  await tables.initialize(isInMemory: true);
  leases.track(tables.lease);
  return tables;
}

/// Inserts the account [handle] in [db].
Account accountOf({required LedgerTables db, required String handle, int credits = 0}) =>
    db.accounts.insert(AccountDraft(handle: handle, credits: credits)).orThrow();

/// Inserts the topic [name] in [db].
Topic topicOf({required LedgerTables db, required String name}) => db.topics.insert(TopicDraft(name)).orThrow();

/// Inserts the post [body] of [author] in [db], listing [topics].
Post postOf({required LedgerTables db, required Account author, required String body, List<Topic> topics = const []}) =>
    db.posts.insert(PostDraft(author: author, body: body, topics: topics)).orThrow();

/// How many rows the table [table] of [db] holds, hidden ones included.
int rowsIn({required LedgerTables db, required String table}) =>
    db.database.select('SELECT count(*) AS n FROM "$table"').single['n'] as int;

/// Moves the `created_at` of every row of [table] back by [age].
void age({required LedgerTables db, required String table, required Duration age}) =>
    db.database.execute('UPDATE "$table" SET created_at = created_at - ?', [age.inMicroseconds]);
