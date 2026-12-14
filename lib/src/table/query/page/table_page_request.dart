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

import 'package:fiber_database/src/table/query/page/table_cursor.dart';
import 'package:meta/meta.dart';

/// A request for one page of the rows of a query: [size] rows after the
/// cursor [after], or from the first row without one.
///
/// ```dart
/// TablePageRequest? request = const TablePageRequest(size: 100);
/// while (request != null) {
///   final page = db.notes.all.page(request);
///   show(page.items);
///   request = page.next;
/// }
/// ```
@immutable
final class TablePageRequest {
  /// How many rows a page holds when the request does not say.
  static const int defaultSize = 50;

  /// How many rows the page holds at most, 1 or more.
  final int size;

  /// The end of the previous page, `null` for the first page.
  final TableCursor? after;

  /// The first page of [size] rows when [after] is left out, the page that
  /// follows [after] otherwise.
  ///
  /// A [size] of 0 or less makes `page` throw an [ArgumentError], in a
  /// release build as in debug: such a page would never end a loop over
  /// the pages.
  const TablePageRequest({this.size = defaultSize, this.after});

  /// Throws an [ArgumentError] when [size] is 0 or less.
  @internal
  void checkSize() {
    if (size < 1) {
      throw ArgumentError.value(size, 'size', 'A page holds at least one row');
    }
  }

  @override
  bool operator ==(Object other) => other is TablePageRequest && other.size == size && other.after == after;

  @override
  int get hashCode => Object.hash(size, after);
}
