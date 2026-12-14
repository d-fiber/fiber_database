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

import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/query/query.dart';
import 'package:fiber_database/src/table/view/view_query.dart';
import 'package:fiber_database/src/table/view/view_shape.dart';

/// A view of a package, read as its `@DatabaseView` class and reached
/// through the generated `<Package>Tables`.
///
/// Use it for a read that several screens share, such as the number of
/// books of each author: it is queried like a table, with typed columns,
/// but has no insert, update nor delete.
///
/// ```dart
/// final counts = db.bookCounts
///     .order(column: (c) => c.books, isDescending: true)
///     .get();
/// ```
final class ViewClient<T extends Object, W extends Where<W>> {
  final ModuleDatabase _owner;
  final ViewShape<T, W> _shape;

  /// The view of [_shape] in [database].
  ViewClient({required ModuleDatabase database, required this._shape}) : _owner = database;

  /// The name of the view.
  String get name => _shape.name;

  /// Every row of the view.
  ViewQuery<T, W> get all => ViewQuery(owner: _owner, shape: _shape);

  /// The rows that meet every condition [filter] writes.
  ViewQuery<T, W> where(Filter<W> filter) => all.where(filter);

  /// Every row, in the order of [column], the greatest first when
  /// [isDescending].
  ViewQuery<T, W> order({required ColumnPick<W> column, bool isDescending = false}) =>
      all.order(column: column, isDescending: isDescending);
}
