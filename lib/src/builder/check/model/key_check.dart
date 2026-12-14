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
import 'package:fiber_database/src/annotation/key/key_generation.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:source_gen/source_gen.dart';

/// Stops the build when the key [keyName] of [className], [element], is
/// not a value a key may hold, or does not suit the way it is generated.
void checkKey({
  required ClassElement element,
  required String className,
  required List<FieldSpec> fields,
  required String keyName,
}) {
  final keyField = fields.whereType<ValueField>().where((field) => field.isPrimary);
  if (keyField.isEmpty) {
    throw InvalidGenerationSourceError(
      'The key "$keyName" of $className is a related row, a Ref, a list or '
      'an embedded object: a key is an int or a String, or an extension '
      'type over one of them, never nullable. A key of several columns, '
      'such as two related rows, is @Table(primaryKey: [...]).',
      element: element,
    );
  }
  final key = keyField.single;
  final type = key.type;
  if (!_isKeyType(type)) {
    throw InvalidGenerationSourceError(
      'The key "${key.name}" of $className is a ${type.declaration}: $_keyTypes.',
      element: element,
    );
  }
  switch (key.generation) {
    case KeyGeneration.autoIncrement || KeyGeneration.rowId when type.kind != ValueKind.integer:
      throw InvalidGenerationSourceError(
        'The key "${key.name}" of $className is a ${type.declaration}, and '
        'SQLite only gives int keys: use @PrimaryKey() and give each key '
        'yourself, @PrimaryKey.uuid() or @PrimaryKey.ulid() for a key the '
        'table gives, or make it an int.',
        element: element,
      );
    case KeyGeneration.uuid || KeyGeneration.ulid when type.kind != ValueKind.text:
      throw InvalidGenerationSourceError(
        'The key "${key.name}" of $className is a ${type.declaration}, and '
        '@PrimaryKey.${key.generation.name}() gives a text: make it a '
        'String, or an extension type over String.',
        element: element,
      );
    case KeyGeneration():
      break;
  }
  if (key.isIndexed) {
    throw InvalidGenerationSourceError(
      'The key "${key.name}" of $className is already indexed by SQLite: '
      'remove its @Indexed().',
      element: element,
    );
  }
  if (key.isUnique || key.references != null) {
    throw InvalidGenerationSourceError(
      'The key "${key.name}" of $className is already unique and refers '
      'to no other table: remove its @Unique or @References.',
      element: element,
    );
  }
}

/// What a key holds, as the refusals say it.
const String _keyTypes =
    'a key is an int, a String, an enum, or an extension type over one of '
    'them, never nullable nor converted';

bool _isKeyType(FieldType type) =>
    !type.isNullable &&
    type.converter == null &&
    switch (type.kind) {
      ValueKind.integer || ValueKind.text || ValueKind.enumeration || ValueKind.enumIndex => true,
      _ => false,
    };

/// Stops the build when a field [names] lists as the key of [className],
/// [element], cannot be part of a key.
void checkCompositeKey({
  required ClassElement element,
  required String className,
  required List<FieldSpec> fields,
  required List<String> names,
}) {
  for (final name in names) {
    final field = fields.firstWhere((field) => field.name == name);
    final problem = switch (field) {
      ValueField(:final type) when !_isKeyType(type) => 'is a ${type.declaration}: $_keyTypes',
      ValueField(isUnique: true) ||
      ValueField(isIndexed: true) => 'is already indexed by the key: remove its @Unique or @Indexed',
      KeyHolderField(isNullable: true) => 'may be null, and a key is never null',
      KeyHolderField(isUnique: true) => 'is already indexed by the key: remove its @Unique',
      ListField() || EmbeddedField() => 'is a list or an embedded object, which a key cannot hold',
      ValueField() || KeyHolderField() => null,
    };
    if (problem != null) {
      throw InvalidGenerationSourceError(
        'The field "$name" of $className, in its primaryKey, $problem.',
        element: element,
      );
    }
  }
}
