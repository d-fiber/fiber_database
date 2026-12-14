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
import 'package:fiber_database/src/table/query/query.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// The rows of a table reached through a link model, such as the tags of a
/// book through a `BookTag` that also keeps when the tag was added.
///
/// The generated code returns one for each link model, a `@Table` that
/// holds two related rows and the data of their link. [where] and [order]
/// write on the columns of the link, so the data of the link can filter
/// and order the rows reached. Run it by [get], [links], [count] or
/// [stream].
///
/// ```dart
/// final tags = db.books.tagsOf(book).order(column: (l) => l.addedAt).get();
/// ```
@immutable
final class Through<B extends Object, L extends Object, WL extends Where<WL>, UL extends Updates<UL>> {
  final FilteredQuery<L, WL, UL> _links;
  final B Function(L link) _far;
  final List<_LinkOrder<WL>> _order;
  final int? _limit;
  final int? _offset;

  /// The rows [far] reads from each link that [links] reads.
  const Through({required FilteredQuery<L, WL, UL> links, required B Function(L link) far})
    : this._(links: links, far: far, order: const [], limit: null, offset: null);

  const Through._({
    required this._links,
    required this._far,
    required this._order,
    required this._limit,
    required this._offset,
  });

  Through<B, L, WL, UL> _copy({
    FilteredQuery<L, WL, UL>? links,
    List<_LinkOrder<WL>>? order,
    int? limit,
    int? offset,
  }) => Through._(
    links: links ?? _links,
    far: _far,
    order: order ?? _order,
    limit: limit ?? _limit,
    offset: offset ?? _offset,
  );

  /// The links that also meet every condition [filter] writes.
  Through<B, L, WL, UL> where(Filter<WL> filter) => _copy(links: _links.where(filter));

  /// The links in the order of [column], the greatest first when
  /// [isDescending], after the columns already ordered by.
  Through<B, L, WL, UL> order({required ColumnPick<WL> column, bool isDescending = false}) => _copy(
    order: [
      ..._order,
      _LinkOrder(column: column, isDescending: isDescending),
    ],
  );

  /// These rows, [count] at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  Through<B, L, WL, UL> limit(int count) => _copy(limit: RangeError.checkNotNegative(count, 'count'));

  /// These rows, skipping the first [count].
  ///
  /// Throws a [RangeError] when [count] is negative.
  Through<B, L, WL, UL> offset(int count) => _copy(offset: RangeError.checkNotNegative(count, 'count'));

  /// The rows reached, in the order of their links.
  List<B> get() => [for (final link in links()) _far(link)];

  /// The links themselves, with their data and both rows they link.
  List<L> links() => _run(plain: (query) => query.get(), sorted: (query) => query.get());

  /// How many rows are reached.
  int count() => _run(plain: (query) => query.count(), sorted: (query) => query.count());

  /// The rows reached now, then again after each write of the links, as
  /// `Query.stream` does.
  Stream<List<B>> stream({bool isDistinct = true}) => _links.session.follow(get, isDistinct: isDistinct);

  /// Runs [plain] on the links without order, or [sorted] on the links in
  /// their order, each one bounded by the limit and the offset.
  R _run<R>({
    required R Function(FilteredQuery<L, WL, UL> query) plain,
    required R Function(FilteredSortedQuery<L, WL, UL> query) sorted,
  }) {
    if (_order.isEmpty) return plain(_bounded(_links));
    var query = _links.order(column: _order.first.column, isDescending: _order.first.isDescending);
    for (final term in _order.skip(1)) {
      query = query.order(column: term.column, isDescending: term.isDescending);
    }
    return sorted(_bounded(query));
  }

  Q _bounded<Q extends QueryBase<L, WL, UL, Q>>(Q query) {
    var bounded = query;
    if (_limit case final limit?) {
      bounded = bounded.limit(limit);
    }
    if (_offset case final offset?) {
      bounded = bounded.offset(offset);
    }
    return bounded;
  }
}

/// One column the links are ordered by.
final class _LinkOrder<WL extends Where<WL>> {
  final ColumnPick<WL> column;
  final bool isDescending;

  const _LinkOrder({required this.column, required this.isDescending});
}
