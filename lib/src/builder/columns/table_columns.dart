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
import 'package:fiber_database/src/builder/columns/table_column.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/foreign_key.dart';
import 'package:fiber_database/src/schema/table/index_group.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';

/// The columns of the tables of the models of a package, in the order the
/// generated code reads and writes them: each field in order, a related
/// row as the column of its key, an embedded object as its columns, a list
/// as none.
final class TableColumns {
  /// The package and its models.
  final PackageSpec package;

  /// The columns of the models of [package].
  const TableColumns(this.package);

  /// The columns of the table of [model].
  List<TableColumn> of(ModelSpec model) => ofFields(fields: model.fields, prefix: '', receiver: 'value');

  /// The tables of every model and of every list, as the history keeps
  /// them: the tables of the models in order, then the tables of the lists.
  List<TableSchema> get tables => [
    for (final model in package.models) tableOf(model),
    for (final model in package.models)
      for (final list in model.lists) listTable(model: model, list: list),
  ];

  /// The table of [model]: its columns, the hidden column of a table with
  /// soft delete, its indexes of several columns and its search. The unique
  /// indexes of a table with soft delete leave the trash out.
  TableSchema tableOf(ModelSpec model) {
    final columns = of(model).map((column) => _withoutCoveredIndex(column: column.schema, model: model)).toList();
    final isUniqueUsed = columns.any((column) => column.isUnique) || model.groups.any((group) => group.isUnique);
    return TableSchema(
      name: model.tableIn(package.module),
      columns: [
        ...columns,
        if (model.isSoftDelete)
          const ColumnSchema(name: ModelSpec.deletedColumn, kind: ValueKind.dateTime, isRequired: false),
      ],
      indexGroups: model.groups
          .map(
            (group) => IndexGroup(
              columns: group.fields.map((name) => columnOf(model: model, name: name)).toList(),
              isUnique: group.isUnique,
            ),
          )
          .toList(),
      searchColumns: model.searchFields.map((field) => field.column).toList(),
      isWithoutRowId: model.isWithoutRowId,
      isUniqueAmongLive: model.isSoftDelete && isUniqueUsed,
    );
  }

  /// The other tables a delete of the rows of [table] can change through
  /// their references: the rows deleted with it (`OnChange.cascade`), and
  /// those whose reference becomes null (`OnChange.setNull`), followed
  /// from table to table, in the order of [tables].
  ///
  /// A query that reads one of them reads again after such a delete, even
  /// though the delete names [table] only.
  List<String> cascadesOf(String table) {
    final all = tables;
    final deleted = <String>{table};
    final changed = <String>{};
    final pending = [table];
    while (pending.isNotEmpty) {
      final parent = pending.removeLast();
      for (final child in all) {
        for (final column in child.columns) {
          final reference = column.references;
          if (reference == null || reference.table != parent) continue;
          switch (reference.onDelete) {
            case OnChange.cascade:
              changed.add(child.name);
              if (deleted.add(child.name)) pending.add(child.name);
            case OnChange.setNull:
              changed.add(child.name);
            case OnChange.restrict:
            case OnChange.noAction:
              break;
          }
        }
      }
    }
    return [
      for (final candidate in all)
        if (candidate.name != table && changed.contains(candidate.name)) candidate.name,
    ];
  }

  /// The column of the field [name] of [model], a value, a related row or
  /// a `Ref`.
  static String columnOf({required ModelSpec model, required String name}) =>
      switch (model.fields.firstWhere((field) => field.name == name)) {
        ValueField(:final column) || KeyHolderField(:final column) => column,
        ListField() || EmbeddedField() => name,
      };

  /// [column] without the index of its own when an index of several
  /// columns of [model], or its key of several columns, starts with it:
  /// SQLite finds its rows through that index already.
  ColumnSchema _withoutCoveredIndex({required ColumnSchema column, required ModelSpec model}) {
    if (!column.isIndexed) return column;
    final firsts = {
      for (final group in model.groups) columnOf(model: model, name: group.fields.first),
      if (model.primaryKey.isNotEmpty) columnOf(model: model, name: model.primaryKey.first),
    };
    if (!firsts.contains(column.name)) return column;
    return ColumnSchema(
      name: column.name,
      kind: column.kind,
      isRequired: column.isRequired,
      isPrimary: column.isPrimary,
      isAutoIncrement: column.isAutoIncrement,
      isUnique: column.isUnique,
      defaultSql: column.defaultSql,
      references: column.references,
    );
  }

  /// The table of the list [list] of [model]: the key of the owner, the key
  /// of the item and its position.
  TableSchema listTable({required ModelSpec model, required ListField list}) {
    final target = package.model(list.target)!;
    return TableSchema(
      name: model.listTableIn(module: package.module, field: list),
      columns: [
        ColumnSchema(
          name: model.linkColumn,
          kind: model.key.type.kind,
          isRequired: true,
          isIndexed: true,
          references: ForeignKey(
            table: model.tableIn(package.module),
            column: model.key.column,
            onDelete: OnChange.cascade,
          ),
        ),
        ColumnSchema(
          name: target.linkColumn,
          kind: target.key.type.kind,
          isRequired: true,
          isIndexed: true,
          references: ForeignKey(
            table: target.tableIn(package.module),
            column: target.key.column,
            onDelete: target.onDelete == OnChange.setNull ? OnChange.cascade : target.onDelete,
          ),
        ),
        const ColumnSchema(name: 'position', kind: ValueKind.integer, isRequired: true),
      ],
    );
  }

  /// The columns of [fields], each name starting with [prefix], written
  /// from the expression [receiver] that holds the fields.
  List<TableColumn> ofFields({required List<FieldSpec> fields, required String prefix, required String receiver}) => [
    for (final field in fields) ..._columnsOf(field: field, prefix: prefix, receiver: receiver),
  ];

  List<TableColumn> _columnsOf({required FieldSpec field, required String prefix, required String receiver}) {
    final access = '$receiver.${field.name}';
    switch (field) {
      case ValueField():
        return [
          TableColumn(
            schema: ColumnSchema(
              name: '$prefix${field.column}',
              kind: field.type.kind,
              isRequired: !field.type.isNullable,
              isPrimary: field.isPrimary,
              isAutoIncrement: field.generation == KeyGeneration.autoIncrement,
              isUnique: field.isUnique,
              isIndexed: field.isIndexed || (field.references != null && !field.isUnique && !field.isPrimary),
              defaultSql: field.defaultSql,
              references: switch (field.references) {
                final target? => _foreignKey(target: target, onDelete: field.onDelete),
                null => null,
              },
            ),
            write: field.type.writeCode(access),
          ),
        ];
      case RelationField():
        final target = package.model(field.target)!;
        final key = target.key;
        return [
          TableColumn(
            schema: _keyHolderSchema(field: field, prefix: prefix, target: target, isIndexed: !field.isUnique),
            write: key.type.writeCode('$access${field.isNullable ? '?' : ''}.${key.name}'),
          ),
        ];
      case RefField():
        final target = package.model(field.target)!;
        final key = target.key.type;
        final cast = '(ref.key as ${key.code})';
        return [
          TableColumn(
            schema: _keyHolderSchema(field: field, prefix: prefix, target: target, isIndexed: field.isIndexed),
            write: field.isNullable
                ? 'switch ($access) { null => null, final ref => '
                      '${key.writeCode(cast)} }'
                : key.writeCode('($access.key as ${key.code})'),
          ),
        ];
      case ListField():
        return const [];
      case EmbeddedField():
        return ofFields(fields: field.fields, prefix: '$prefix${field.column}_', receiver: access);
    }
  }

  ColumnSchema _keyHolderSchema({
    required KeyHolderField field,
    required String prefix,
    required ModelSpec target,
    required bool isIndexed,
  }) => ColumnSchema(
    name: '$prefix${field.column}',
    kind: target.key.type.kind,
    isRequired: !field.isNullable,
    isPrimary: field.isPrimary,
    isUnique: field.isUnique,
    isIndexed: isIndexed,
    references: _foreignKey(target: field.target, onDelete: field.onDelete ?? target.onDelete),
  );

  ForeignKey? _foreignKey({required String target, required OnChange onDelete}) {
    final model = package.model(target);
    if (model == null) return null;
    return ForeignKey(table: model.tableIn(package.module), column: model.key.column, onDelete: onDelete);
  }
}
