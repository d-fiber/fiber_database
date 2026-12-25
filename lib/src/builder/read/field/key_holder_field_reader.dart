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
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/annotated_field.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/read/on_change_reader.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:source_gen/source_gen.dart';

/// Reads a field that holds the key of another row: a related row, such
/// as `final Author author`, or a `Ref` of one, such as
/// `final Ref<Folder> parent`, both kept as that key in a column of their
/// own, always indexed.
final class KeyHolderFieldReader {
  /// The field read.
  final FieldElement field;

  /// The parameter of the constructor that sets the field.
  final FormalParameterElement parameter;

  /// The `@Table` class whose key the field holds.
  final ClassElement target;

  /// Stops the build with a reason about the field.
  final FieldRefusal refuse;

  /// Whether the field is the key of its model, or part of it.
  final bool isKey;

  /// A reader of [field], set by [parameter] of the constructor, which
  /// refers to the `@Table` class [target], the key of its model when
  /// [isKey], refused through [refuse].
  const KeyHolderFieldReader({
    required this.field,
    required this.parameter,
    required this.target,
    required this.refuse,
    required this.isKey,
  });

  String get _name => field.name ?? '';

  String get _targetName => target.name ?? '';

  bool get _isNullable => field.type.nullabilitySuffix == NullabilitySuffix.question;

  /// The field, a related row read with the row that holds it.
  RelationField readRelation() {
    _refuseValueAnnotations('a related row, kept as its key in a column always indexed');
    _refuseDefault(what: 'a related row', given: 'the row');
    return RelationField(
      name: _name,
      isRequired: parameter.isRequired,
      column: _column(),
      target: _targetName,
      isNullable: _isNullable,
      isUnique: checkers.unique.hasAnnotationOf(field),
      isPrimary: isKey,
      onDelete: _onDelete(),
      renamedFrom: field.renamedColumn(refuse),
    );
  }

  /// The field, a `Ref` whose row is read on demand.
  RefField readRef() {
    _refuseValueAnnotations('a Ref, kept as the key of a $_targetName in a column always indexed');
    _refuseDefault(what: 'a Ref', given: 'the Ref');
    final isUnique = checkers.unique.hasAnnotationOf(field);
    return RefField(
      name: _name,
      isRequired: parameter.isRequired,
      column: _column(),
      target: _targetName,
      isNullable: _isNullable,
      isUnique: isUnique,
      isIndexed: !isUnique && !isKey,
      isPrimary: isKey,
      onDelete: _onDelete(),
      renamedFrom: field.renamedColumn(refuse),
    );
  }

  void _refuseValueAnnotations(String what) =>
      field.refuseAnnotations(refuse: refuse, refused: checkers.valueOnly, what: what);

  /// Refuses a default other than null for the field, [what], which the
  /// model gives as [given].
  void _refuseDefault({required String what, required String given}) {
    if (parameter.hasDefaultValue && parameter.computeConstantValue()?.isNull != true) {
      refuse(
        'is $what with a default value: give $given when the model is '
        'built, or make the field nullable',
      );
    }
  }

  /// The column of the key, `<field>_id` unless a `@ColumnName` names it.
  String _column() {
    final column = checkers.columnName.firstAnnotationOf(field) == null ? '${snakeCase(_name)}_id' : field.columnName;
    if (!sqlIdentifier.isValid(column)) {
      refuse(
        "has the column name '$column', which is not lowercase letters, "
        'digits and underscores',
      );
    }
    return column;
  }

  /// What deleting the row the field refers to does, from its
  /// `@References`, or `null` without one.
  OnChange? _onDelete() {
    final annotation = checkers.references.firstAnnotationOf(field);
    if (annotation == null) return null;
    final reader = ConstantReader(annotation);
    if (!reader.read('table').isNull) {
      refuse(
        'is a $_targetName, whose type already names the table it refers '
        'to: write @References(onDelete: ...) without table',
      );
    }
    final onDelete = onChangeOf(reader.read('onDelete'));
    if (onDelete == OnChange.setNull && !_isNullable) {
      refuse(
        'refers to another row with OnChange.setNull, but cannot hold null, '
        'so deleting that row would fail: make it nullable, or choose '
        'another OnChange',
      );
    }
    return onDelete;
  }
}
