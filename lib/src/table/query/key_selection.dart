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

import 'package:fiber_database/src/table/query/key_query.dart';
import 'package:fiber_database/src/table/query/selection.dart';

/// At most one entry of a root: `key(id)`, or any selector of a unique
/// column.
///
/// [get] gives the entry or `null`, and [require] the entry or an error
/// that names the key. A DAO gives its callers a [KeySelection] made of a
/// `KeyQuery` with [KeySelection.of]:
///
/// ```dart
/// final class TasksDao {
///   KeySelection<Task> key(TaskId id) => KeySelection.of(_tables.tasks.key(id));
/// }
///
/// dao.key(id).get();     // Task?
/// dao.key(id).require(); // Task, or a StateError
/// dao.key(id).stream();  // Stream<Task?>
/// dao.key(id).delete();
/// ```
abstract base class KeySelection<T extends Object> extends Selection<T, T?> {
  /// A selection of one entry, for the classes that extend it.
  const KeySelection();

  /// The row [query] reads, as a selection whose [delete] throws a
  /// `DatabaseWriteRejectedError` when the table refuses it, such as a row
  /// another row still relates to.
  ///
  /// Building it runs nothing: each operation runs [query] again.
  const factory KeySelection.of(KeyQuery<T, Object?, Object?, Object?> query) = _KeyQuerySelection<T>;

  /// The selected entry.
  ///
  /// Throws a [StateError] naming the key when there is none.
  T require();
}

/// The row of a key, seen as a [KeySelection].
final class _KeyQuerySelection<T extends Object> extends KeySelection<T> {
  final KeyQuery<T, Object?, Object?, Object?> _query;

  const _KeyQuerySelection(this._query);

  @override
  T? get() => _query.get();

  @override
  T require() => _query.require();

  @override
  Stream<T?> stream() => _query.stream();

  @override
  int count() => _query.count();

  @override
  bool exists() => _query.exists();

  @override
  void delete() => _query.delete().orThrow();
}
