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

import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// Moves to the trash, and brings back, the rows that depend on a row of a
/// table with soft delete.
///
/// A row put in the trash takes along the rows of the other tables with
/// soft delete whose foreign key to it deletes them on a delete (`onDelete:
/// OnChange.cascade`), and theirs in turn. Every row of one operation gets
/// the same trash time, a stamp no other operation of the database shares:
/// a restore brings back the rows of that stamp below the rows it restores,
/// and only those, so a child trashed on its own before stays in the trash.
///
/// The foreign keys are read from the database itself, so a table of
/// another module is followed too; tables without soft delete are left
/// alone, as a soft delete removes no row they could point to.
@internal
final class TrashCascade {
  static final Expando<TrashCascade> _all = Expando('the trash cascades');
  static const String _deleted = NodeShape.deletedColumn;

  /// How many row identities one statement names at most.
  static const int _chunk = 200;
  final CommonDatabase _database;
  int _schema = -1;
  final Map<String, List<_Child>> _children = {};
  final Map<String, _Identity> _identities = {};
  final Set<String> _stampedFrom = {};
  int _lastStamp = 0;

  TrashCascade._(this._database);

  /// The cascade of [database], created at the first call.
  factory TrashCascade.of(CommonDatabase database) => _all[database] ??= TrashCascade._(database);

  /// Whether a row of [table] has rows with soft delete that depend on it.
  bool hasChildren(String table) => _childrenOf(table).isNotEmpty;

  /// A trash time for one operation on [table], at [now] in microseconds:
  /// never the time of another operation, even within one microsecond or
  /// after the clock went back.
  int stamp({required String table, required int now}) {
    _refresh();
    if (_stampedFrom.add(table)) {
      for (final name in {table, ..._descendantsOf(table)}) {
        final latest = _database.select('SELECT max(${_quote(_deleted)}) FROM ${_quote(name)}').rows.single.single;
        if (latest is int && latest > _lastStamp) _lastStamp = latest;
      }
    }
    return _lastStamp = now > _lastStamp ? now : _lastStamp + 1;
  }

  /// Puts in the trash, with [stamp], the rows that depend on the rows of
  /// [table] trashed with [stamp], and theirs in turn. Returns the tables
  /// it changed, which it announces.
  Set<String> trash({required String table, required int stamp}) {
    final changed = <String>{};
    void visit(String parent) {
      for (final child in _childrenOf(parent)) {
        _database.execute(
          'UPDATE ${_quote(child.table)} SET ${_quote(_deleted)} = ? '
          'WHERE ${_quote(_deleted)} IS NULL AND (${child.from}) IN '
          '(SELECT ${child.to} FROM ${_quote(parent)} '
          'WHERE ${_quote(_deleted)} = ?)',
          [stamp, stamp],
        );
        if (_database.updatedRows == 0) continue;
        changed.add(child.table);
        visit(child.table);
      }
    }

    visit(table);
    TableChanges.of(_database).touched(changed);
    return changed;
  }

  /// The identity and the trash time of the rows of [table] in the trash
  /// that [where] selects with [parameters], read before they are brought
  /// back.
  List<List<Object?>> trashedRows({required String table, required String where, required List<Object?> parameters}) {
    final identity = _identityOf(table);
    return _database
        .select(
          'SELECT ${identity.columns}, ${_quote(_deleted)} '
          'FROM ${_quote(table)} AS t0 WHERE ($where) '
          'AND ${_quote(_deleted)} IS NOT NULL',
          parameters,
        )
        .rows;
  }

  /// Brings back the rows trashed with the same stamp as each row of
  /// [restored], the rows of [table] just brought back, as [trashedRows]
  /// read them, below them. Returns the tables it changed, which it
  /// announces.
  Set<String> restore({required String table, required List<List<Object?>> restored}) {
    final changed = <String>{};
    final width = _identityOf(table).width;
    final byStamp = <int, List<List<Object?>>>{};
    for (final row in restored) {
      if (row[width] case final int stamp) {
        (byStamp[stamp] ??= []).add(row.sublist(0, width));
      }
    }
    void visit({required String parent, required List<List<Object?>> rows, required int stamp}) {
      final parentIdentity = _identityOf(parent);
      for (final child in _childrenOf(parent)) {
        final identity = _identityOf(child.table);
        final found = <List<Object?>>[];
        for (var start = 0; start < rows.length; start += _chunk) {
          final chunk = rows.sublist(start, start + _chunk < rows.length ? start + _chunk : rows.length);
          found.addAll(
            _database.select(
              'SELECT ${identity.columns} FROM ${_quote(child.table)} '
              'WHERE ${_quote(_deleted)} = ? AND (${child.from}) IN '
              '(SELECT ${child.to} FROM ${_quote(parent)} '
              'WHERE (${parentIdentity.columns}) IN '
              '(${_values(chunk)}))',
              [stamp, for (final row in chunk) ...row],
            ).rows,
          );
        }
        if (found.isEmpty) continue;
        for (var start = 0; start < found.length; start += _chunk) {
          final chunk = found.sublist(start, start + _chunk < found.length ? start + _chunk : found.length);
          _database.execute(
            'UPDATE ${_quote(child.table)} SET ${_quote(_deleted)} = NULL '
            'WHERE (${identity.columns}) IN (${_values(chunk)})',
            [for (final row in chunk) ...row],
          );
        }
        changed.add(child.table);
        visit(parent: child.table, rows: found, stamp: stamp);
      }
    }

    for (final MapEntry(key: stamp, value: rows) in byStamp.entries) {
      visit(parent: table, rows: rows, stamp: stamp);
    }
    TableChanges.of(_database).touched(changed);
    return changed;
  }

  static String _values(List<List<Object?>> rows) {
    final row = '(${List.filled(rows.first.length, '?').join(', ')})';
    return 'VALUES ${List.filled(rows.length, row).join(', ')}';
  }

  Set<String> _descendantsOf(String table) {
    final found = <String>{};
    void visit(String parent) {
      for (final child in _childrenOf(parent)) {
        if (found.add(child.table)) visit(child.table);
      }
    }

    visit(table);
    return found;
  }

  /// Forgets what it read of the schema once a migration changed it.
  void _refresh() {
    final version = _database.select('PRAGMA schema_version').rows.single.single! as int;
    if (version == _schema) return;
    _schema = version;
    _children.clear();
    _identities.clear();
    _stampedFrom.clear();
  }

  List<_Child> _childrenOf(String parent) {
    _refresh();
    return _children[parent] ??= _discover(parent);
  }

  List<_Child> _discover(String parent) {
    final children = <_Child>[];
    final tables = _database.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%'",
    );
    for (final row in tables) {
      final table = row['name'] as String;
      if (!_hasColumn(table: table, column: _deleted)) continue;
      final keys = <int, List<_Pair>>{};
      for (final key in _database.select(
        'SELECT id, "table", "from", "to", on_delete '
        'FROM pragma_foreign_key_list(?) ORDER BY id, seq',
        [table],
      )) {
        if (key['table'] != parent || key['on_delete'] != 'CASCADE') continue;
        (keys[key['id'] as int] ??= []).add(_Pair(from: key['from'] as String, to: key['to'] as String?));
      }
      for (final pairs in keys.values) {
        final primary = _primaryKeyOf(parent);
        final to = [
          for (var index = 0; index < pairs.length; index++)
            pairs[index].to ?? (index < primary.length ? primary[index] : 'rowid'),
        ];
        children.add(
          _Child(table: table, from: pairs.map((pair) => _quote(pair.from)).join(', '), to: to.map(_quote).join(', ')),
        );
      }
    }
    return children;
  }

  bool _hasColumn({required String table, required String column}) =>
      _database.select('SELECT 1 FROM pragma_table_info(?) WHERE name = ?', [table, column]).isNotEmpty;

  List<String> _primaryKeyOf(String table) => _database
      .select('SELECT name FROM pragma_table_info(?) WHERE pk > 0 ORDER BY pk', [table])
      .map((row) => row['name'] as String)
      .toList();

  _Identity _identityOf(String table) {
    _refresh();
    return _identities[table] ??= _readIdentity(table);
  }

  _Identity _readIdentity(String table) {
    final sql =
        _database.select(
              "SELECT sql FROM sqlite_master WHERE type = 'table' "
              'AND name = ?',
              [table],
            ).firstOrNull?['sql']
            as String?;
    final isWithoutRowId = sql != null && sql.toUpperCase().contains('WITHOUT ROWID');
    final columns = isWithoutRowId ? _primaryKeyOf(table) : const ['rowid'];
    return _Identity(columns: columns.map(_quote).join(', '), width: columns.length);
  }

  static String _quote(String name) => '"${name.replaceAll('"', '""')}"';
}

/// A table with soft delete whose foreign key [from] points to the columns
/// [to] of its parent, and deletes its rows with it.
final class _Child {
  final String table;
  final String from;
  final String to;

  const _Child({required this.table, required this.from, required this.to});
}

/// One column of a foreign key and the column of the parent it points to,
/// `null` for the primary key.
final class _Pair {
  final String from;
  final String? to;

  const _Pair({required this.from, required this.to});
}

/// The columns that name one row of a table: its rowid, or its key for a
/// table without one.
final class _Identity {
  final String columns;
  final int width;

  const _Identity({required this.columns, required this.width});
}
