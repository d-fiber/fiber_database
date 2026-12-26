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
import 'catalog/database.tables.g.dart';
import 'catalog/novel.dart';
import 'catalog/writer.dart';

/// Sets up the tables of the module `catalog` in memory, the lease kept by
/// [leases].
Future<CatalogTables> initializeCatalog(LeaseTracker leases) async {
  final tables = CatalogTables();
  await tables.initialize(isInMemory: true);
  leases.track(tables.lease);
  return tables;
}

/// Inserts the writer [name] in [db].
Writer writerOf({required CatalogTables db, required String name}) =>
    db.writers.insert(WriterDraft(name: name)).orThrow();

/// Inserts the novel [title] of [writer], of [pages] pages, in [db].
Novel novelOf({
  required CatalogTables db,
  required Writer writer,
  required String title,
  int pages = 100,
  String? isbn,
}) => db.novels.insert(NovelDraft(title: title, writer: writer, pages: pages, isbn: isbn)).orThrow();
