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

import 'package:fiber_database/src/table/read/loaded.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/expiry.dart';
import 'package:meta/meta.dart';

/// Reads the model of a table from [row], whose columns start at [at],
/// the lists of the model taken from [loaded].
typedef NodeReader<T> = T Function(RowValues row, int at, Loaded loaded);

/// What a read knows of one table: its name, its columns, its key, the
/// tables it relates to, and how to build its model from a row.
///
/// The builder writes one for each `@Table` class; an app never builds one
/// itself.
@immutable
base class NodeShape<T extends Object> {
  /// The name of the table.
  final String name;

  /// The columns of the table, in the order [read] reads them.
  final List<String> columns;

  /// The column of the primary key.
  final String key;

  /// The rows of other tables that each row holds.
  final List<RelationShape> relations;

  /// The lists of rows of other tables that each row holds.
  final List<ListShape<Object>> lists;
  final NodeReader<T> _read;
  static final Expando<int> _keyOffsets = Expando('the offset of a key');

  /// Whether a delete keeps the row aside, out of the reads, rather than
  /// deleting it.
  final bool isSoftDelete;

  /// How long a row lives, read from a column, or `null` when the rows
  /// never expire.
  final Expiry? expiry;

  /// Whether the table is declared with `@Table(isWithoutRowId: true)`.
  final bool isWithoutRowId;

  /// The hidden column of the deleted rows of a table with [isSoftDelete].
  static const String deletedColumn = 'deleted_at';

  /// The shape of the table [name], written by the builder.
  const NodeShape({
    required this.name,
    required this.columns,
    required this.key,
    required this._read,
    this.relations = const [],
    this.lists = const [],
    this.isSoftDelete = false,
    this.expiry,
    this.isWithoutRowId = false,
  });

  /// Builds a model from the columns of [row], which start at [at], its
  /// lists taken from [loaded].
  ///
  /// Within one read, a row met several times, such as the author of many
  /// books, is built once and the same model is shared.
  T read(RowValues row, int at, Loaded loaded) {
    final decoded = isSharingRows ? loaded.decodedOf(this) : null;
    if (decoded == null) return _read(row, at, loaded);
    final offset = _keyOffsets[this] ??= columns.indexOf(key);
    final identity = offset < 0 ? null : row.values[at + offset];
    if (identity == null) return _read(row, at, loaded);
    if (decoded[identity] case final T known) return known;
    return decoded[identity] = _read(row, at, loaded);
  }

  /// Whether [key] alone names one row, so that a read builds the model
  /// of a row met several times once.
  @protected
  bool get isSharingRows => true;

  /// The columns that name one row.
  List<String> get rowColumns => isWithoutRowId ? [key] : const ['rowid'];
}

/// A link from one table to the rows of another one: a related row or a
/// list.
@immutable
sealed class LinkShape {
  /// The name of the link, such as `author`.
  String get segment;
}

/// A field whose type is another `@Table` model, such as the author of a
/// book.
final class RelationShape implements LinkShape {
  @override
  final String segment;

  /// The column of this table that holds the key of the related row.
  final String column;

  /// The table of the related row.
  final NodeShape<Object> target;

  /// Whether the field takes null.
  final bool isNullable;

  /// The relation kept in the column [column], to a row of [target].
  const RelationShape({required this.segment, required this.column, required this.target, required this.isNullable});
}

/// A field whose type is a `List` of another `@Table` model, such as the
/// tags of a book, kept in order.
final class ListShape<T extends Object> implements LinkShape {
  @override
  final String segment;

  /// The column of [table] that keeps the position of an item in its list.
  static const String position = 'position';

  /// The table of the links.
  final String table;

  /// The column of the key of the owner in its own table.
  final String ownerKey;

  /// The column of [table] that holds the key of the owner.
  final String owner;

  /// The column of [table] that holds the key of the item.
  final String item;

  /// The table of the items.
  final NodeShape<T> target;

  /// The list kept in [table], whose items are rows of [target].
  const ListShape({
    required this.segment,
    required this.table,
    required this.ownerKey,
    required this.owner,
    required this.item,
    required this.target,
  });

  /// The items of [rows] grouped by the key of their owner, in order.
  @internal
  Map<Object, List<T>> group({required List<List<Object?>> rows, required Loaded loaded}) {
    final groups = <Object, List<T>>{};
    for (final row in rows) {
      (groups[row[0]!] ??= <T>[]).add(target.read(RowValues(row), 1, loaded));
    }
    return {for (final MapEntry(:key, :value) in groups.entries) key: List.unmodifiable(value)};
  }

  /// The list of the owner whose key is [owner], from [loaded]: empty when
  /// the read skipped this list.
  List<T> of({required Loaded loaded, required Object owner}) => switch (loaded.groupsOf(this)) {
    final Map<Object, List<T>> groups => groups[owner] ?? const [],
    _ => const [],
  };
}
