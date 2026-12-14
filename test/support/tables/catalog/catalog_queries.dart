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

import 'novel_line.dart';

/// The statements of the catalog written in SQL.
abstract interface class CatalogQueries {
  /// The titles of the novels of [min] pages or more, in order.
  @SqlQuery('SELECT title FROM catalog_novels WHERE pages >= :min ORDER BY title')
  List<String> titlesOver(int min);

  /// The line of the novel [id], or `null`.
  @SqlQuery('SELECT title, pages FROM catalog_novels WHERE id = :id')
  NovelLine? line(int id);

  /// The lines of the novels of [writer] with at least [pages] pages, now
  /// and after each change.
  @SqlQuery(
    'SELECT title, pages FROM catalog_novels WHERE writer_id = :writer '
    'AND pages >= :pages ORDER BY title',
  )
  Stream<List<NovelLine>> lines({required int writer, required int pages});

  /// The titles of the [count] longest novels after the first [skip], each
  /// one with its pages times [factor].
  @SqlQuery(
    'SELECT title, pages * :factor AS pages FROM catalog_novels '
    'ORDER BY pages DESC LIMIT :count OFFSET :skip',
  )
  List<NovelLine> longest({required int count, required int skip, required int factor});

  /// How many labels the novels hold, now and after each change, in an SQL
  /// written in capitals.
  @SqlQuery('SELECT COUNT(*) FROM CATALOG_NOVEL_LABELS')
  Stream<List<int>> labelCount();

  /// The novels of each writer, read through the view of the counts, now
  /// and after each change of the novels behind it.
  @SqlQuery('SELECT novels FROM catalog_writer_counts ORDER BY novels')
  Stream<List<int>> novelCounts();
}
