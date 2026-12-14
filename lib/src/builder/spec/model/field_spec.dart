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
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/builder/spec/model/stamp.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:meta/meta.dart';

/// What the builder read of one field of a `@Table` class, or of a class
/// embedded in one.
///
/// Its family is closed: a value kept in one column, a related row kept as
/// its key, a lazy reference kept as its key, a list kept in a table of
/// its own, and an object embedded in several columns.
@immutable
sealed class FieldSpec {
  /// The name of the field, and of its constructor parameter.
  final String name;

  /// Whether its constructor parameter is required.
  final bool isRequired;

  /// The default value of its constructor parameter as Dart, or `null`.
  final String? defaultCode;

  /// The old column of the field, from `@RenamedFrom`, or `null`.
  final String? renamedFrom;

  const FieldSpec({required this.name, required this.isRequired, this.defaultCode, this.renamedFrom});
}

/// A field kept in one column that holds the key of a row of another
/// table: a related row or a lazy reference.
sealed class KeyHolderField extends FieldSpec {
  /// The column that holds the key of the row.
  final String column;

  /// The model class of the row.
  final String target;

  /// Whether the field takes null.
  final bool isNullable;

  /// Whether no two rows refer to the same row.
  final bool isUnique;

  /// Whether the column is part of a primary key of several columns.
  final bool isPrimary;

  /// What happens to the row when the row it refers to is deleted, from
  /// `@References(onDelete: ...)`, or `null` for the `onDelete` of the
  /// `@Table` of [target].
  final OnChange? onDelete;

  const KeyHolderField({
    required super.name,
    required super.isRequired,
    required this.column,
    required this.target,
    required this.isNullable,
    super.renamedFrom,
    this.isUnique = false,
    this.isPrimary = false,
    this.onDelete,
  });
}

/// A field of a value type, kept in one column.
final class ValueField extends FieldSpec {
  /// The name of its column, without the prefix of an embedded object.
  final String column;

  /// Its type.
  final FieldType type;

  /// Whether it is the primary key, or part of it.
  final bool isPrimary;

  /// Who gives its value to each new row, for the key.
  final KeyGeneration generation;

  /// Whether no two rows share its value.
  final bool isUnique;

  /// Whether its column has an index.
  final bool isIndexed;

  /// The model class whose key it holds through `@References`, or `null`.
  final String? references;

  /// What happens to the row when the row it refers to is deleted.
  final OnChange onDelete;

  /// The default value of its column as SQL, or `null`.
  final String? defaultSql;

  /// Whether a new row that leaves it out takes the time of the insert,
  /// from `@Default.now()`.
  final bool isDefaultNow;

  /// The time the table keeps in it, from `@CreatedAt` or `@UpdatedAt`,
  /// or `null`.
  final Stamp? stamp;

  /// Whether it counts the writes of the row, from `@Version`.
  final bool isVersion;

  /// The rules its value follows, each one as the Dart that builds it.
  final List<String> rules;

  /// Whether the full-text search reads it.
  final bool isSearchable;

  /// The field [name], kept in the column [column].
  const ValueField({
    required super.name,
    required super.isRequired,
    required this.column,
    required this.type,
    super.defaultCode,
    super.renamedFrom,
    this.isPrimary = false,
    this.generation = KeyGeneration.app,
    this.isUnique = false,
    this.isIndexed = false,
    this.references,
    this.onDelete = OnChange.noAction,
    this.defaultSql,
    this.isDefaultNow = false,
    this.stamp,
    this.isVersion = false,
    this.rules = const [],
    this.isSearchable = false,
  });

  /// Whether the table gives its value to each new row, so that a draft
  /// leaves it out.
  bool get isGenerated => generation != KeyGeneration.app;

  /// Whether the table always sets its value, so that a draft leaves it
  /// out.
  bool get isMaintained => stamp != null || isVersion;
}

/// A field whose type is another `@Table` model: the related row, kept as
/// its key in the column [column] and read back by a join.
final class RelationField extends KeyHolderField {
  /// The field [name], holding a row of [target].
  const RelationField({
    required super.name,
    required super.isRequired,
    required super.column,
    required super.target,
    required super.isNullable,
    super.renamedFrom,
    super.isUnique,
    super.isPrimary,
    super.onDelete,
  });
}

/// A field whose type is a `Ref` of a `@Table` model: the key of a row,
/// kept in the column [column] and loaded on demand.
final class RefField extends KeyHolderField {
  /// Whether its column has an index, always but for a unique one.
  final bool isIndexed;

  /// The field [name], referring to a row of [target].
  const RefField({
    required super.name,
    required super.isRequired,
    required super.column,
    required super.target,
    required super.isNullable,
    super.renamedFrom,
    super.isUnique,
    super.isPrimary,
    super.onDelete,
    this.isIndexed = false,
  });
}

/// A field whose type is a `List` of another `@Table` model, kept in a
/// table of its own: the key of the owner, the key of the item and its
/// position.
final class ListField extends FieldSpec {
  /// The model class of the items.
  final String target;

  /// The field [name], holding rows of [target].
  const ListField({required super.name, required super.isRequired, required this.target, super.defaultCode});
}

/// A field whose type is a plain immutable class, embedded in the columns
/// of the table, one per field of that class, each one named after
/// [column] and the field.
final class EmbeddedField extends FieldSpec {
  /// What starts the name of each of its columns, followed by `_`.
  final String column;

  /// The embedded class.
  final String className;

  /// The library that declares it.
  final String libraryUri;

  /// Its fields: values, or other embedded objects.
  final List<FieldSpec> fields;

  /// The field [name], holding a [className] whose fields are [fields].
  const EmbeddedField({
    required super.name,
    required super.isRequired,
    required this.column,
    required this.className,
    required this.libraryUri,
    required this.fields,
  });
}
