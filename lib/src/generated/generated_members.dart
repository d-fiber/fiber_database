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

import 'package:fiber_database/src/table/client/table_client.dart';
import 'package:fiber_database/src/table/field/column_scope.dart';
import 'package:fiber_database/src/table/field/columns.dart';
import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/query/search_query.dart';
import 'package:fiber_database/src/table/write/updates.dart';

/// What the generated columns read of the columns they extend.
///
/// The generated tables call it; an app does not.
extension GeneratedColumnsExtension<R extends Object> on Columns<R> {
  /// The scope the generated columns write their conditions to, and build
  /// their related and embedded columns from.
  ///
  /// ```dart
  /// late final AuthorColumns<R> author = AuthorColumns(
  ///   columnScope.joinedScope(segment: 'author', column: 'author_id', key: 'id'),
  /// );
  /// ```
  ColumnScope<R> get columnScope => scope;
}

/// The scopes the generated columns of a relation and of an embedded value
/// are built on.
///
/// The generated tables call it; an app does not.
extension GeneratedColumnScopeExtension<R extends Object> on ColumnScope<R> {
  /// The scope of the row the column [column] relates to, through its key
  /// [key], named [segment] in the joins.
  ///
  /// ```dart
  /// columnScope.joinedScope(segment: 'author', column: 'author_id', key: 'id')
  /// ```
  ColumnScope<R> joinedScope({required String segment, required String column, required String key}) =>
      joined(segment: segment, column: column, key: key);

  /// The scope of the value embedded in the columns that start with
  /// [column].
  ///
  /// ```dart
  /// columnScope.embeddedScope('address')
  /// ```
  ColumnScope<R> embeddedScope(String column) => embedded(column);
}

/// What the generated extension of a table reads of it.
///
/// The generated tables call it; an app does not.
extension GeneratedTableClientExtension<
  T extends Object,
  K extends Object,
  W extends Where<W>,
  U extends Updates<U>,
  D extends Object
>
    on TableClient<T, K, W, U, D> {
  /// The tables this table belongs to, which the generated queries of its
  /// relations read the other tables from.
  ///
  /// ```dart
  /// NotesTables get _tables => tables as NotesTables;
  /// ```
  ModuleDatabase get tables => owner;

  /// The rows whose searchable fields match [text], the most relevant
  /// first, for the generated `search` of a model with `@Searchable`
  /// fields.
  ///
  /// ```dart
  /// db.SearchQuery<Note, NoteWhere> search(String text) => matching(text);
  /// ```
  SearchQuery<T, W> matching(String text) => searchQuery(text);
}
