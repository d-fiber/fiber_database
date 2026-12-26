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

import 'package:fiber_database/src/annotation/index/index.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:meta/meta_meta.dart';

/// Marks a class whose instances are the rows of a table.
///
/// Use it to store a model: the builder writes the table, typed queries on
/// its fields and the migrations from one version to the next. You write a
/// plain immutable class; you never write SQL to create or change tables.
///
/// ```dart
/// @Table(name: 'books', unique: [Index(['author', 'title'])])
/// final class Book {
///   const Book({
///     required this.id,
///     required this.title,
///     required this.author,
///     this.tags = const [],
///   });
///
///   final BookId id;
///   final String title;
///   final Author author;
///   final List<Tag> tags;
/// }
///
/// final db = MyAppTables();
/// await db.initialize();
/// final books = db.books.where((o) => o.title.startsWith('A')).get();
/// ```
///
/// The class is final with final fields and one unnamed constructor taking
/// each field as a named parameter. The field `id` is the key (see
/// `@PrimaryKey` for other choices). A field can be a value (`int`,
/// `String`, `DateTime`, an enum...), another `@Table` model (a related
/// row), a `List` of another model, or a plain immutable class whose fields
/// are stored alongside.
///
/// The table is read through a getter named [name] on the generated
/// `<Package>Tables`, `db.books` here. Without [name], the class name in
/// snake_case and in the plural is used.
///
/// Flutter also has a `Table` widget: a file that imports both hides one,
/// such as `import 'package:material_ui/material_ui.dart' hide Table;`.
@Target({TargetKind.classType})
final class Table {
  /// The name of the table's getter: lowercase letters, digits and
  /// underscores.
  final String? name;

  /// What happens to the rows that point to a row of this table when it is
  /// deleted.
  ///
  /// By default the delete is refused while a row points to it. With
  /// [OnChange.cascade], a list loses the deleted item.
  final OnChange onDelete;

  /// The fields of a key made of several fields, in order, or empty for a
  /// key of one field.
  final List<String> primaryKey;

  /// The groups of fields queries often filter or sort by together, to
  /// make those queries fast on a large table.
  final List<Index> indexes;

  /// The groups of fields no two rows may share all the values of.
  final List<Index> unique;

  /// Whether a delete moves the row to a trash instead of deleting it.
  ///
  /// Use it when the user can undo a delete: the reads leave trashed rows
  /// out, `trashed` lists them, `restore` brings one back and `purge`
  /// deletes it for good.
  final bool isSoftDelete;

  /// How long a row lives after its `@CreatedAt` time, or `null` to keep
  /// every row.
  ///
  /// Use it for data that goes stale, such as a cache or a log: older rows
  /// are left out of the reads and deleted in the background.
  final Duration? expiresAfter;

  /// The name the table had before, so the next version renames it and
  /// keeps its rows.
  final String? renamedFrom;

  /// Whether the rows are stored by their key only, which makes the file
  /// smaller and reads by key faster.
  ///
  /// Use it for small rows read and written by a text key or a key of
  /// several fields, such as a counter per screen. The build refuses it on
  /// an `int` key (already as fast) and on a table with `@Searchable`
  /// fields; `page` is not available on such a table. Changing it on a
  /// shipped table needs a `@MigrationStep`.
  final bool isWithoutRowId;

  /// A table named [name], or after its class when it is `null`.
  const Table({
    this.name,
    this.onDelete = OnChange.noAction,
    this.primaryKey = const [],
    this.indexes = const [],
    this.unique = const [],
    this.isSoftDelete = false,
    this.expiresAfter,
    this.renamedFrom,
    this.isWithoutRowId = false,
  });
}
