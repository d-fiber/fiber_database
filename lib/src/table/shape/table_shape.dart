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

import 'package:fiber_database/src/annotation/key/key_generation.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/row/row_values.dart';
import 'package:fiber_database/src/table/shape/column_rule.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/write/updates.dart';

/// Writes a model, or a draft, as the values of the columns of its table,
/// in order.
typedef RowWriter<T> = List<Object?> Function(T value);

/// Writes the lists of a model, or of a draft: for each list of the table,
/// in order, the keys of its items as stored.
typedef ListWriter<T> = List<List<Object>> Function(T value);

/// Builds the model a write stored from the columns [row] it returned and
/// the value [source] it wrote.
typedef StoredReader<T, S> = T Function(RowValues row, S source);

/// Builds the typed columns of a table, called [alias] in the query.
typedef WhereFactory<W> = W Function(String alias);

/// A key as stored: one value per column of the key, in order.
typedef KeyEncoder<K> = List<Object> Function(K key);

/// What the builder knows of one table: what a read knows, and how to
/// write a model or its draft.
///
/// The builder writes one for each `@Table` class; an app never builds one
/// itself. [T] is the model, [K] the type of its key, [W] its typed
/// columns, [U] its typed updates, and [D] the draft an insert takes: the
/// model itself, or a generated class without the key when the table gives
/// the key.
final class TableShape<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    extends NodeShape<T> {
  /// Who gives the key of each new row.
  final KeyGeneration keyGeneration;

  /// The columns [writeDraft] writes, in order.
  final List<String> draftColumns;

  /// The columns of a key of several columns, in order, or empty for a key
  /// of one column, [key].
  final List<String> keyColumns;

  /// The column of the `@CreatedAt` field, or `null`.
  final String? createdAt;

  /// The column of the `@UpdatedAt` field, or `null`.
  final String? updatedAt;

  /// The column of the `@Version` field, or `null`.
  final String? version;

  /// The columns of the `@Default.now()` fields, which take the time of
  /// the insert when a new row leaves them null.
  final List<String> defaultNow;

  /// The rules of the columns, checked before each write.
  final List<ColumnRule> rules;

  /// The groups of columns no two rows share, such as a `@Unique` column,
  /// one of which `unique(...)` names.
  final List<List<String>> uniqueGroups;

  /// The table of the text search, or `null` for a table without one.
  final String? search;

  /// The field of each column, by column, such as `address.street` for
  /// the column `address_street`: what a rejected write names.
  final Map<String, String> fields;

  /// The other tables a delete of a row can change through an `onDelete`
  /// cascade or set null, the tables of the lists left out: the streams
  /// that read them read again after a delete.
  final List<String> cascades;

  /// Writes a model as the values of the columns.
  final RowWriter<T> write;

  /// Writes a draft as the values of the columns, the key left out when
  /// [isAutoIncrement].
  final RowWriter<D> writeDraft;

  /// Builds the model an upsert or an update stored.
  final StoredReader<T, T> stored;

  /// Builds the model an insert stored.
  final StoredReader<T, D> storedDraft;

  /// Writes the lists of a model, or `null` for a table without list.
  final ListWriter<T>? writeLists;

  /// Writes the lists of a draft, or `null` for a table without list.
  final ListWriter<D>? writeDraftLists;

  /// The key of a model.
  final K Function(T row) keyOf;

  /// A key as stored.
  final KeyEncoder<K> encodeKey;

  /// A new set of the typed columns.
  final WhereFactory<W> where;

  /// A new, empty set of the values of an update.
  final U Function() updates;

  /// The shape of the table [name], written by the builder.
  const TableShape({
    required super.name,
    required super.columns,
    required super.key,
    required super.read,
    required this.keyGeneration,
    required this.draftColumns,
    required this.write,
    required this.writeDraft,
    required this.stored,
    required this.storedDraft,
    required this.keyOf,
    required this.encodeKey,
    required this.where,
    required this.updates,
    super.relations,
    super.lists,
    super.isSoftDelete,
    super.expiry,
    super.isWithoutRowId,
    this.writeLists,
    this.writeDraftLists,
    this.keyColumns = const [],
    this.createdAt,
    this.updatedAt,
    this.version,
    this.defaultNow = const [],
    this.rules = const [],
    this.uniqueGroups = const [],
    this.search,
    this.fields = const {},
    this.cascades = const [],
  });

  /// The columns of the key, in order.
  List<String> get keyColumnNames => keyColumns.isEmpty ? [key] : keyColumns;

  @override
  bool get isSharingRows => keyColumns.isEmpty;

  @override
  List<String> get rowColumns => isWithoutRowId ? keyColumnNames : const ['rowid'];

  /// The field of the column [column]: the one the builder wrote, else
  /// [column] in lower camel case, `email_address` as `emailAddress`.
  String fieldOf(String column) =>
      fields[column] ?? column.replaceAllMapped(RegExp('_([a-z0-9])'), (match) => match[1]!.toUpperCase());

  /// Whether the database gives the key of each new row, never reusing the
  /// key of a deleted one.
  bool get isAutoIncrement => keyGeneration == KeyGeneration.autoIncrement;

  /// Whether the database gives the key of each new row.
  bool get isGivingRowId => keyGeneration == KeyGeneration.autoIncrement || keyGeneration == KeyGeneration.rowId;
}
