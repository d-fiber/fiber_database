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

import 'package:fiber_database/src/table/read/row_source.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';

/// Writes the query of a projection, at most [limit] rows when given.
typedef SelectWriter = void Function(SqlStatement statement, int? limit);

/// Reads one value of a projection from a row.
typedef SelectReader<V> = V Function(List<Object?> row);

/// The values of some columns of the rows of a query, run by [get],
/// [first] or [stream]: what `select`, `select2` and `select3` return.
///
/// Use it when a screen needs a column or two, such as the titles of a
/// list: it reads only those, not the whole models.
///
/// ```dart
/// final titles = db.books.order(column: (b) => b.title).select((b) => b.title).get();
/// ```
@immutable
final class SelectQuery<V> {
  final RowSource _session;
  final SelectWriter _write;
  final SelectReader<V> _read;

  /// The projection of [_session] that [_write] writes and [_read] reads.
  @internal
  const SelectQuery({required this._session, required this._write, required this._read});

  /// The values of every row, in the order of the query.
  List<V> get() => _rows(null);

  /// The values of the first row, or `null` when the query reads none.
  V? first() => _rows(1).firstOrNull;

  /// The values now, then again after each write of the table, as
  /// `Query.stream` does.
  Stream<List<V>> stream({bool isDistinct = true}) => _session.follow(get, isDistinct: isDistinct);

  List<V> _rows(int? limit) {
    final statement = SqlStatement();
    _write(statement, limit);
    return [for (final row in _session.readRows(statement)) _read(row)];
  }
}
