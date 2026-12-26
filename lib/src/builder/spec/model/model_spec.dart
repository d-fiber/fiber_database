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
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/group_spec.dart';
import 'package:fiber_database/src/builder/spec/model/stamp.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:meta/meta.dart';

/// What the builder read of one `@Table` class.
@immutable
final class ModelSpec {
  /// The name of the class.
  final String className;

  /// The library that declares it.
  final String libraryUri;

  /// What follows the name of the module in the name of its table, and the
  /// name of its getter in snake_case.
  final String tableName;

  /// What happens to the rows that relate to a deleted row of this table.
  final OnChange onDelete;

  /// Its fields, in the order of their declaration.
  final List<FieldSpec> fields;

  /// The fields of a primary key of several columns, in order, or empty.
  final List<String> primaryKey;

  /// Its indexes of several fields.
  final List<GroupSpec> groups;

  /// Whether a delete keeps the row aside, in the column `deleted_at`.
  final bool isSoftDelete;

  /// How long a row lives after its `@CreatedAt`, or `null`.
  final Duration? expiresAfter;

  /// The old name of the table, after the module, or `null`.
  final String? renamedFrom;

  /// Whether the table is `WITHOUT ROWID`.
  final bool isWithoutRowId;

  /// The hidden column of a table with [isSoftDelete].
  static const String deletedColumn = 'deleted_at';

  /// The model [className], declared in the library [libraryUri].
  const ModelSpec({
    required this.className,
    required this.libraryUri,
    required this.tableName,
    required this.onDelete,
    required this.fields,
    this.primaryKey = const [],
    this.groups = const [],
    this.isSoftDelete = false,
    this.expiresAfter,
    this.renamedFrom,
    this.isWithoutRowId = false,
  });

  /// Whether the primary key holds several columns.
  bool get isKeyComposite => primaryKey.isNotEmpty;

  /// The field of the primary key, for a key of one column.
  ValueField get key => fields.whereType<ValueField>().firstWhere((field) => field.isPrimary);

  /// The fields of the primary key, in order.
  List<FieldSpec> get keyFields =>
      isKeyComposite ? primaryKey.map((name) => fields.firstWhere((f) => f.name == name)).toList() : [key];

  /// Who gives the key of each new row.
  KeyGeneration get keyGeneration => isKeyComposite ? KeyGeneration.app : key.generation;

  /// Whether the table gives the key, so that an insert takes a draft.
  bool get isDraftUsed => keyGeneration != KeyGeneration.app;

  /// The fields a draft holds: every field but a generated key and the
  /// fields the table maintains.
  List<FieldSpec> get draftFields => [
    for (final field in fields)
      if (!isDraftUsed || !(field is ValueField && (field.isGenerated || field.isMaintained))) field,
  ];

  /// The field of [stamp], or `null`.
  ValueField? stampField(Stamp stamp) =>
      fields.whereType<ValueField>().where((field) => field.stamp == stamp).firstOrNull;

  /// The field of `@Version`, or `null`.
  ValueField? get versionField => fields.whereType<ValueField>().where((field) => field.isVersion).firstOrNull;

  /// The fields of its full-text search, in order.
  List<ValueField> get searchFields => [
    for (final field in fields)
      if (field is ValueField && field.isSearchable) field,
  ];

  /// Its related rows, in order.
  List<RelationField> get relations => fields.whereType<RelationField>().toList();

  /// Its lazy references, in order.
  List<RefField> get refs => fields.whereType<RefField>().toList();

  /// Its lists, in order.
  List<ListField> get lists => fields.whereType<ListField>().toList();

  /// The name of the generated typed columns of its table as a related row.
  String get columnsName => '${className}Columns';

  /// The name of the generated typed columns of a related row of it that
  /// may be missing.
  String get nullableColumnsName => 'Nullable${className}Columns';

  /// The name of the generated typed columns of its table.
  String get whereName => '${className}Where';

  /// The name of the generated typed updates.
  String get updatesName => '${className}Updates';

  /// The name of the generated draft, or of the model when it has none.
  String get draftName => isDraftUsed ? '${className}Draft' : className;

  /// The name of the generated key class of a key of several columns.
  String get keyClassName => '${className}Key';

  /// The type of its key: the generated key class for a key of several
  /// columns.
  String get keyTypeCode => isKeyComposite ? keyClassName : key.type.code;

  /// The name of the generated extension of its table.
  String get tableExtensionName => '${className}TableExtension';

  /// The name of the generated extension of the model, with `copyWith`.
  String get modelExtensionName => '${className}CopyExtension';

  /// The name of the generated mixin of the equality of the model.
  String get equalityName => '${className}Equality';

  /// The name of the generated shape of its table.
  String get shapeName => '_${lowerFirst(className)}Shape';

  /// The name of the generated shape of its list [field].
  String listShapeName(ListField field) => '_${lowerFirst(className)}${upperFirst(field.name)}List';

  /// The name of its getter on the generated tables.
  String get getterName => camelCase(tableName);

  /// The name of its table in the module [module].
  String tableIn(String module) => '${module}_$tableName';

  /// The name of the table of its list [field] in the module [module].
  String listTableIn({required String module, required ListField field}) =>
      '${tableIn(module)}_${snakeCase(field.name)}';

  /// The column of a list table that holds the key of a row of this table.
  String get linkColumn => '${snakeCase(className)}_id';
}
