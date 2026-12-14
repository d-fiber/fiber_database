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

import 'package:analyzer/dart/element/element.dart';
import 'package:collection/collection.dart';
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/group_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/model/stamp.dart';
import 'package:fiber_database/src/schema/sql/sql_type.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:source_gen/source_gen.dart';

/// Stops the build when [model], read from [element], combines its options
/// in a way the tables cannot follow: two stamps of one kind, two
/// versions, an expiry without its `@CreatedAt`, a search without an int
/// key, a list with a key of several columns, or an index group that names
/// no column.
void checkModel({required ClassElement element, required ModelSpec model}) {
  final className = model.className;
  Never refuse(String reason) => throw InvalidGenerationSourceError('$className $reason.', element: element);
  for (final stamp in Stamp.values) {
    final stamped = [
      for (final field in model.fields)
        if (field is ValueField && field.stamp == stamp) field.name,
    ];
    if (stamped.length > 1) {
      refuse(
        'has ${stamped.length} @${upperFirst(stamp.name)}() fields '
        '(${stamped.join(', ')}): keep one',
      );
    }
  }
  final versions = [
    for (final field in model.fields)
      if (field is ValueField && field.isVersion) field.name,
  ];
  if (versions.length > 1) {
    refuse(
      'has ${versions.length} @Version() fields (${versions.join(', ')}): '
      'keep one',
    );
  }
  if (model.expiresAfter case final expiry?) {
    if (expiry <= Duration.zero) {
      refuse(
        'has @Table(expiresAfter: $expiry), which would hide every row: '
        'give it a positive duration, such as Duration(days: 7)',
      );
    }
    if (model.stampField(Stamp.createdAt) == null) {
      refuse(
        'has @Table(expiresAfter: ...) but no @CreatedAt() field, which '
        'tells the age of each row: add `@CreatedAt() final DateTime '
        'createdAt;`',
      );
    }
  }
  if (model.searchFields.isNotEmpty && (model.isKeyComposite || model.key.type.kind != ValueKind.integer)) {
    refuse(
      'has @Searchable() fields, but its key is not one int: the search '
      'index follows the rows by the int key SQLite keeps for each one, '
      'which a String key or a key of several columns does not keep. Give '
      'the model an int id',
    );
  }
  if (model.isWithoutRowId && !model.isKeyComposite && model.key.type.kind.sqlType == SqlType.integer) {
    refuse(
      'has @Table(isWithoutRowId: true), but its key "${model.key.name}" is '
      'one int, which already is the row id of SQLite: remove the option, '
      'which only serves a key that is a text or several columns',
    );
  }
  if (model.isKeyComposite && model.lists.isNotEmpty) {
    refuse(
      'has a key of several columns and the list '
      '"${model.lists.first.name}": the table of a list holds the key of '
      'its owner in one column. Give the model an int id, or keep the '
      'items in a model that holds a $className',
    );
  }
  final isHidingColumn =
      model.isSoftDelete &&
      model.fields.any(
        (field) => switch (field) {
          ValueField(:final column) || KeyHolderField(:final column) => column == ModelSpec.deletedColumn,
          ListField() || EmbeddedField() => false,
        },
      );
  if (isHidingColumn) {
    refuse(
      'has @Table(isSoftDelete: true) and a field whose column is '
      '${ModelSpec.deletedColumn}, the hidden column of the deleted rows: '
      'give the field another column with @ColumnName',
    );
  }
  for (final group in model.groups) {
    _checkGroup(element: element, model: model, group: group);
  }
}

void _checkGroup({required ClassElement element, required ModelSpec model, required GroupSpec group}) {
  final kind = group.isUnique ? 'unique' : 'indexes';
  final listed = "Index(['${group.fields.join("', '")}'])";
  Never refuse(String reason) =>
      throw InvalidGenerationSourceError('@Table($kind: [$listed]) on ${model.className} $reason.', element: element);
  if (group.fields.length < 2) {
    refuse(
      'names one field: an index of one field is @Indexed() or @Unique() '
      'on that field',
    );
  }
  if (group.fields.toSet().length != group.fields.length) {
    refuse('names a field twice');
  }
  for (final name in group.fields) {
    final field = model.fields.where((field) => field.name == name);
    if (field.isEmpty) {
      refuse('names "$name", which is no field of ${model.className}');
    }
    switch (field.single) {
      case ValueField() || KeyHolderField():
        break;
      case ListField() || EmbeddedField():
        refuse(
          'names "$name", a list or an embedded object, which no column '
          'holds: an index names values, related rows and Refs',
        );
    }
  }
  bool same(List<String> other) => const ListEquality<String>().equals(other, group.fields);
  if (model.isKeyComposite && same(model.primaryKey)) {
    refuse(
      'names the fields of the primary key, in its order: the primary key '
      'already ${group.isUnique ? 'keeps them unique' : 'indexes them'}, '
      'remove this ${group.isUnique ? 'unique constraint' : 'index'}',
    );
  }
  final twins = model.groups.where((other) => other.isUnique == group.isUnique && same(other.fields));
  if (twins.length > 1) {
    refuse('is declared twice: keep one');
  }
  if (!group.isUnique && model.groups.any((other) => other.isUnique && same(other.fields))) {
    refuse(
      'names the same fields, in the same order, as @Table(unique: '
      '[$listed]): the unique constraint already indexes them, remove this '
      'index',
    );
  }
}
