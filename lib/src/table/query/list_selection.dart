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

import 'package:fiber_database/src/table/query/query.dart';
import 'package:fiber_database/src/table/query/selection.dart';

/// Many entries of a root: `all`, `keys(...)`, `where(...)` or any
/// selector of a column that several rows share.
///
/// [get] gives a list, empty when nothing is selected, never `null`. A DAO
/// gives its callers a [ListSelection] made of a query with
/// [ListSelection.of], with no class of its own:
///
/// ```dart
/// final class TasksDao {
///   ListSelection<Task> get all => ListSelection.of(_tables.tasks.order(column: (o) => o.dueAt));
/// }
///
/// dao.all.get();     // List<Task>
/// dao.all.stream();  // Stream<List<Task>>
/// dao.all.delete();
/// ```
abstract base class ListSelection<T extends Object> extends Selection<T, List<T>> {
  /// A selection of many entries, for the classes that extend it.
  const ListSelection();

  /// The rows [query] reads, as a selection whose [delete] throws a
  /// `DatabaseWriteRejectedError` when the table refuses it, such as a row
  /// another row still relates to.
  ///
  /// Building it runs nothing: each operation runs [query] again.
  const factory ListSelection.of(QueryBase<T, Object?, Object?, Object?> query) = _QuerySelection<T>;
}

/// The rows of a query, seen as a [ListSelection].
final class _QuerySelection<T extends Object> extends ListSelection<T> {
  final QueryBase<T, Object?, Object?, Object?> _query;

  const _QuerySelection(this._query);

  @override
  List<T> get() => _query.get();

  @override
  Stream<List<T>> stream() => _query.stream();

  @override
  int count() => _query.count();

  @override
  bool exists() => _query.exists();

  @override
  void delete() => _query.delete().orThrow();
}
