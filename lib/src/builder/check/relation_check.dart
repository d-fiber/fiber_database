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

import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:source_gen/source_gen.dart';

/// Checks the relations of the models of [package]: each one names a model
/// of the package, a key of the right type, an `onDelete` its field can
/// follow, and no loop, which would make a read load rows without end.
///
/// Throws an [InvalidGenerationSourceError] that names the field and what
/// to change.
void checkRelations(PackageSpec package) {
  for (final model in package.models) {
    for (final field in model.fields) {
      switch (field) {
        case KeyHolderField(:final target):
          final related = _targetOf(package: package, model: model, field: field.name, target: target);
          final onDelete = field.onDelete ?? related.onDelete;
          if (onDelete == OnChange.setNull && !field.isNullable) {
            throw InvalidGenerationSourceError(
              'The field "${field.name}" of ${model.className} refers to a '
              '$target with onDelete: OnChange.setNull, but cannot hold '
              'null, so deleting a $target would fail: make it nullable, '
              'or give it another onDelete.',
            );
          }
        case ListField(:final target):
          _targetOf(package: package, model: model, field: field.name, target: target);
        case ValueField(references: final target?):
          _checkReference(package: package, model: model, field: field, target: target);
        case ValueField():
        case EmbeddedField():
          break;
      }
    }
  }
  _checkLoops(package);
}

ModelSpec _targetOf({
  required PackageSpec package,
  required ModelSpec model,
  required String field,
  required String target,
}) {
  final related = package.model(target);
  if (related == null) {
    throw InvalidGenerationSourceError(
      'The field "$field" of ${model.className} holds a $target, a @Table '
      'model of another package: a relation stays inside its package, whose '
      'module creates both tables. Keep the key of the $target in a field of '
      'the type of that key instead.',
    );
  }
  if (related.isKeyComposite) {
    throw InvalidGenerationSourceError(
      'The field "$field" of ${model.className} refers to a $target, whose '
      'key holds several columns, which one column cannot hold: give $target '
      'an int id, kept with its primaryKey as a unique group, '
      '@Table(unique: [Index([...])]).',
    );
  }
  final keyKind = related.key.type.kind;
  if (keyKind == ValueKind.enumeration || keyKind == ValueKind.enumIndex) {
    throw InvalidGenerationSourceError(
      'The field "$field" of ${model.className} refers to a $target, whose '
      'key is the enum ${related.key.type.code}, which a related row, a Ref '
      'or a list does not hold: keep the key in a field of that enum with '
      '@References(table: $target), or give $target an int id.',
    );
  }
  return related;
}

void _checkReference({
  required PackageSpec package,
  required ModelSpec model,
  required ValueField field,
  required String target,
}) {
  final referred = package.model(target);
  if (referred == null) {
    throw InvalidGenerationSourceError(
      'The field "${field.name}" of ${model.className} refers to $target, '
      'which is no @Table model of this package: a reference stays inside '
      'its package.',
    );
  }
  if (referred.isKeyComposite) {
    throw InvalidGenerationSourceError(
      'The field "${field.name}" of ${model.className} refers to $target, '
      'whose key holds several columns, which one column cannot hold.',
    );
  }
  final key = referred.key.type;
  if (key.kind != field.type.kind || (key.kind == ValueKind.enumeration && key.code != field.type.code)) {
    throw InvalidGenerationSourceError(
      'The field "${field.name}" of ${model.className} refers to $target, '
      'whose key is a ${key.code}, but holds a ${field.type.code}: give it '
      'the type of that key.',
    );
  }
}

/// Refuses a model that reaches itself through its related rows and its
/// lists, since a read loads every related row and every list.
void _checkLoops(PackageSpec package) {
  final done = <String>{};
  void visit({required ModelSpec model, required List<String> path, required List<String> fields}) {
    final at = path.indexOf(model.className);
    if (at >= 0) {
      throw InvalidGenerationSourceError(_loopMessage(models: path.sublist(at), fields: fields.sublist(at)));
    }
    if (done.contains(model.className)) return;
    for (final field in model.fields) {
      final target = switch (field) {
        RelationField(:final target) || ListField(:final target) => target,
        ValueField() || EmbeddedField() || RefField() => null,
      };
      if (target != null) {
        visit(
          model: package.model(target)!,
          path: [...path, model.className],
          fields: [...fields, '${model.className}.${field.name}'],
        );
      }
    }
    done.add(model.className);
  }

  for (final model in package.models) {
    visit(model: model, path: const [], fields: const []);
  }
}

String _loopMessage({required List<String> models, required List<String> fields}) {
  if (models.length == 1) {
    final model = models.single;
    return '${fields.single} is a $model, the model that holds it: reading '
        'a $model would read the $model it holds, then the one that one '
        'holds, without end. Keep a Ref instead, final Ref<$model>? parent, '
        'loaded on demand with resolve.';
  }
  return '${fields.join(' and ')} make a loop through '
      '${[...models, models.first].join(', then ')}: reading one of them '
      'would read the others without end. Keep the relation on one side '
      'only, such as ${fields.last}, and read the other side with the '
      'generated query of the reverse relation, or make one of them a Ref, '
      'loaded on demand.';
}
