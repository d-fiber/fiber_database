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

import 'dart:collection';

import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The statements of the typed tables of one lease, prepared on first use
/// and run again with new values, so that a read or a write does not
/// compile its SQL each time.
///
/// [close] frees them all when the lease is released.
@internal
final class StatementCache {
  static List<List<List<Object?>>>? _recording;

  /// How many statements [recent] keeps, the least recently used freed
  /// first.
  static const int recentCapacity = 32;
  final CommonDatabase Function() _database;
  final Map<String, CommonPreparedStatement> _kept = {};
  final LinkedHashMap<String, CommonPreparedStatement> _recent = LinkedHashMap();
  CommonDatabase? _preparedOn;

  /// A cache of the statements of the database [database] returns.
  StatementCache(CommonDatabase Function() database) : _database = database;

  /// The statement [sql], kept until [close]: a write whose text depends
  /// only on its table, such as an insert or an upsert.
  CommonPreparedStatement kept(String sql) {
    final database = _current();
    return _kept[sql] ??= database.prepare(sql, persistent: true);
  }

  /// The statement [sql], among the [recentCapacity] last ones: a write
  /// whose text depends on its conditions.
  CommonPreparedStatement recent(String sql) {
    final database = _current();
    final found = _recent.remove(sql);
    if (found != null) {
      _recent[sql] = found;
      return found;
    }
    final prepared = database.prepare(sql);
    _recent[sql] = prepared;
    if (_recent.length > recentCapacity) {
      _recent.remove(_recent.keys.first)?.close();
    }
    return prepared;
  }

  /// What [read] returns, the rows of every read it runs added to [raw],
  /// in order.
  static R recording<R>({required List<List<List<Object?>>> raw, required R Function() read}) {
    final outer = _recording;
    _recording = raw;
    try {
      return read();
    } finally {
      _recording = outer;
    }
  }

  /// The rows the read [sql] selects with [parameters].
  ResultSet select({required String sql, required List<Object?> parameters}) {
    final result = recent(sql).select(parameters);
    _recording?.add(result.rows);
    return result;
  }

  /// Frees every statement. The cache prepares them again if it is used
  /// after.
  void close() {
    for (final statement in [..._kept.values, ..._recent.values]) {
      statement.close();
    }
    _kept.clear();
    _recent.clear();
    _preparedOn = null;
  }

  CommonDatabase _current() {
    final database = _database();
    if (!identical(database, _preparedOn)) {
      close();
      _preparedOn = database;
    }
    return database;
  }
}
