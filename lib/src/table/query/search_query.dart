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

import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/read/table_reads.dart';
import 'package:fiber_database/src/table/read/visibility.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The rows of a table that match a text typed by the user, the most
/// relevant first: what the generated `search` of a table with
/// `@Searchable` fields returns.
///
/// Use it for a search box. Each word of the text must start a word of a
/// `@Searchable` field, whatever its case and its accents: `ecol` finds
/// `École`. Run it by [get], [first], [count] or [stream].
///
/// ```dart
/// final found = db.books.search('victor hug').limit(20).get();
/// ```
@immutable
final class SearchQuery<T extends Object, W extends Where<W>> {
  // The marks stay in a word, as the tokenizer of the index keeps them: an
  // accent typed as a letter and a combining mark does not split it.
  static final RegExp _word = RegExp(r'[\p{L}\p{M}\p{N}_]+', unicode: true);
  final TableReads<T> _session;
  final WhereFactory<W> _where;
  final String _search;
  final String _match;
  final Condition? _condition;
  final int? _limit;
  final int? _offset;

  const SearchQuery._({
    required this._session,
    required this._where,
    required this._search,
    required this._match,
    this._condition,
    this._limit,
    this._offset,
  });

  /// The rows of the table of [session] whose search table [search] matches
  /// [text], filtered on the typed columns [where] builds.
  @internal
  factory SearchQuery.of({
    required TableReads<T> session,
    required WhereFactory<W> where,
    required String search,
    required String text,
  }) => SearchQuery._(
    session: session,
    where: where,
    search: search,
    match: _word.allMatches(text).map((word) => '"${word[0]}"*').toList().join(' '),
  );

  SearchQuery<T, W> _copy({Condition? condition, int? limit, int? offset}) => SearchQuery._(
    session: _session,
    where: _where,
    search: _search,
    match: _match,
    condition: condition ?? _condition,
    limit: limit ?? _limit,
    offset: offset ?? _offset,
  );

  /// The rows that also meet every condition [filter] writes.
  ///
  /// Throws a [DatabaseEmptyFilterError] when [filter] writes none.
  SearchQuery<T, W> where(Filter<W> filter) {
    final columns = _where('t0');
    columns.scope.bind(root: columns, conditions: [], clock: _session.owner.lease.clock);
    filter(columns);
    final conditions = columns.scope.conditions;
    if (conditions.isEmpty) {
      throw DatabaseEmptyFilterError();
    }
    return _copy(
      condition: bothOf(
        condition: _condition,
        also: conditions.length == 1 ? conditions.single : Conjunction(conditions),
      ),
    );
  }

  /// This search keeping [count] rows at most.
  ///
  /// Throws a [RangeError] when [count] is negative.
  SearchQuery<T, W> limit(int count) => _copy(limit: RangeError.checkNotNegative(count, 'count'));

  /// This search skipping the first [count] rows.
  ///
  /// Throws a [RangeError] when [count] is negative.
  SearchQuery<T, W> offset(int count) => _copy(offset: RangeError.checkNotNegative(count, 'count'));

  /// The rows that match, the most relevant first.
  ///
  /// Throws a [DatabaseSearchUnavailableError] when the database of the
  /// platform cannot search text.
  List<T> get() => _rows(_limit);

  /// The most relevant row, or `null` when none matches.
  T? first() => _rows(_limit == null || _limit > 1 ? 1 : _limit).firstOrNull;

  /// How many rows match.
  int count() {
    if (_match.isEmpty) return 0;
    final statement = SqlStatement()..write('SELECT count(*) FROM (');
    _write(statement: statement, isWritingColumns: false, limit: _limit);
    statement.write(')');
    return _run(() => _session.readRows(statement)).single.single! as int;
  }

  /// The rows that match now, then again after each write of the table,
  /// as `Query.stream` does.
  Stream<List<T>> stream({bool isDistinct = true}) => _session.follow(read: get, isDistinct: isDistinct);

  List<T> _rows(int? limit) {
    if (_match.isEmpty) return const [];
    final statement = SqlStatement();
    _write(statement: statement, isWritingColumns: true, limit: limit);
    return _run(() => _session.read(statement: statement));
  }

  R _run<R>(R Function() read) {
    try {
      return read();
    } on SqliteException catch (error) {
      if (error.message.contains('no such module')) {
        throw DatabaseSearchUnavailableError(_session.tableName);
      }
      rethrow;
    }
  }

  void _write({required SqlStatement statement, required bool isWritingColumns, required int? limit}) {
    const found = 's';
    final tree = _session.tree;
    statement.write('SELECT ');
    if (isWritingColumns) {
      tree.writeColumns(statement);
    } else {
      statement.write('1');
    }
    statement.write(' FROM ');
    tree.writeRoot(statement);
    statement
      ..write(' JOIN (SELECT rowid AS search_rowid, rank AS search_rank FROM ')
      ..writeIdentifier(_search)
      ..write(' WHERE ')
      ..writeIdentifier(_search)
      ..write(' MATCH ')
      ..writeParameter(_match)
      ..write(') AS ')
      ..writeIdentifier(found)
      ..write(' ON ')
      ..writeColumn(const ColumnRef(alias: found, name: 'search_rowid'))
      ..write(' = ')
      ..writeIdentifier(tree.root.alias)
      ..write('.rowid');
    tree.writeJoins(statement: statement);
    final condition = bothOf(condition: _session.visibility(), also: _condition);
    if (condition != null) {
      statement.write(' WHERE ');
      condition.writeTo(statement);
    }
    statement
      ..write(' ORDER BY ')
      ..writeColumn(const ColumnRef(alias: found, name: 'search_rank'));
    if (limit != null || _offset != null) {
      statement
        ..write(' LIMIT ')
        ..writeParameter(limit ?? -1);
    }
    if (_offset case final offset?) {
      statement
        ..write(' OFFSET ')
        ..writeParameter(offset);
    }
  }
}
