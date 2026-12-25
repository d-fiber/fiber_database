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
import 'package:fiber_database/src/table/row/well_formed_text.dart';
import 'package:fiber_database/src/table/shape/column_rule.dart';
import 'package:fiber_database/src/table/shape/table_shape.dart';
import 'package:fiber_database/src/table/write/key_generator.dart';
import 'package:fiber_database/src/table/write/result/field_name.dart';
import 'package:fiber_database/src/table/write/result/violation.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// The values a write of a table sends: the columns of an insert, the key
/// the table gives, the times and the version it keeps, and the rules the
/// values follow.
@internal
final class WritePlan<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object> {
  /// The table.
  final TableShape<T, K, W, U, D> shape;
  late final List<String> _maintained = [
    for (final column in [shape.createdAt, shape.updatedAt, shape.version])
      if (column != null && !shape.draftColumns.contains(column)) column,
  ];

  /// The columns an insert writes, in order: the key the table gives, the
  /// columns of a draft, then the columns the table keeps.
  late final List<String> insertColumns = [if (_isKeyGenerated) shape.key, ...shape.draftColumns, ..._maintained];
  late final Map<String, int> _insertIndex = _indexOf(insertColumns);

  /// Whether an insert writes the values of its draft alone, with no key,
  /// time nor version the table gives.
  late final bool isWritingDraftAlone = !_isKeyGenerated && _maintained.isEmpty && shape.defaultNow.isEmpty;

  /// For each column of the table, its index among [insertColumns], or -1
  /// for the key the database gives.
  late final List<int> _insertedAt = [for (final column in shape.columns) _insertIndex[column] ?? -1];

  /// Whether the row an insert stores is known without reading it back.
  late final bool isRowKnownOnInsert = [
    for (var index = 0; index < shape.columns.length; index++)
      _insertedAt[index] >= 0 || (shape.isGivingRowId && shape.columns[index] == shape.key),
  ].every((known) => known);
  late final Map<String, int> _columnIndex = _indexOf(shape.columns);
  late final Map<String, ColumnRule> _rulesByColumn = {for (final rule in shape.rules) rule.column: rule};

  /// The plan of the table of [shape].
  WritePlan(this.shape);

  bool get _isKeyGenerated => shape.keyGeneration == KeyGeneration.uuid || shape.keyGeneration == KeyGeneration.ulid;

  /// Whether the row an upsert of a model stores is known without reading
  /// it back: no `@CreatedAt` nor `@Version` to read.
  bool get isRowKnownOnUpsert => shape.createdAt == null && shape.version == null;

  static Map<String, int> _indexOf(List<String> columns) => {
    for (var index = 0; index < columns.length; index++) columns[index]: index,
  };

  /// The values of an insert of [draft] at [now], in the order of
  /// [insertColumns].
  List<Object?> insertValues({required D draft, required DateTime now}) {
    if (isWritingDraftAlone) return shape.writeDraft(draft);
    final micros = now.microsecondsSinceEpoch;
    final values = <Object?>[
      if (_isKeyGenerated) _generatedKey(now),
      ...shape.writeDraft(draft),
      for (final _ in _maintained) null,
    ];
    void set({required String? column, required Object value}) {
      if (column != null) {
        values[_insertIndex[column]!] = value;
      }
    }

    set(column: shape.createdAt, value: micros);
    set(column: shape.updatedAt, value: micros);
    set(column: shape.version, value: 1);
    for (final column in shape.defaultNow) {
      final index = _insertIndex[column];
      if (index != null && values[index] == null) {
        values[index] = micros;
      }
    }
    return values;
  }

  Object _generatedKey(DateTime now) =>
      shape.keyGeneration == KeyGeneration.uuid ? keyGenerator.uuid() : keyGenerator.ulid(now);

  /// The values of [row] in the order of the columns of the table, its
  /// `@UpdatedAt` set to [now], for an update or an upsert.
  List<Object?> modelValues({required T row, required DateTime now}) {
    final values = shape.write(row);
    if (shape.updatedAt case final column?) {
      values[_columnIndex[column]!] = now.microsecondsSinceEpoch;
    }
    return values;
  }

  /// The row an insert of [values] stored with the key [rowId], for a
  /// table whose [isRowKnownOnInsert].
  List<Object?> insertedRow({required List<Object?> values, required int rowId}) => [
    for (final index in _insertedAt)
      if (index < 0) rowId else _asStored(values[index]),
  ];

  /// The row an upsert of [values] stored, for a table whose
  /// [isRowKnownOnUpsert].
  List<Object?> upsertedRow(List<Object?> values) =>
      values.any(_isChangedWhenStored) ? values.map(_asStored).toList() : values;

  /// [value] as stored: a double that is not a number is stored as null,
  /// and a lone surrogate of a text as U+FFFD.
  static Object? _asStored(Object? value) => switch (value) {
    final String text => text.wellFormed,
    _ when _isNotANumber(value) => null,
    _ => value,
  };

  static bool _isNotANumber(Object? value) => value is double && value.isNaN;

  static bool _isChangedWhenStored(Object? value) =>
      _isNotANumber(value) || (value is String && !identical(value.wellFormed, value));

  /// The index of [column] among the columns of the table.
  int indexOf(String column) => _columnIndex[column]!;

  /// The first value of [values], written to [columns] in order, that
  /// breaks a rule of its field, or `null`.
  Violation? check({required List<Object?> values, required List<String> columns}) {
    if (_rulesByColumn.isEmpty) return null;
    for (var index = 0; index < columns.length; index++) {
      final rule = _rulesByColumn[columns[index]];
      final value = values[index];
      if (rule != null && value != null && !rule.rule.accepts(value)) {
        return Violation(field: FieldName(rule.field), rule: rule.rule);
      }
    }
    return null;
  }

  /// The values of the update by key [key] of [updates], in the order of
  /// `WriteStatements.updateByKey`.
  List<Object?> keyedUpdateParameters({required U updates, required List<Object> key, required DateTime now}) {
    final expiry = shape.expiry;
    final updatedAt = shape.updatedAt;
    final assigned = updates.assignedValues;
    final deltas = updates.deltas;
    final parameters = List<Object?>.filled(
      assigned.length + (updatedAt == null ? 0 : 1) + deltas.length + key.length + (expiry == null ? 0 : 1),
      null,
    );
    var at = 0;
    for (final value in assigned) {
      parameters[at++] = value;
    }
    if (updatedAt != null) {
      parameters[at++] = now.microsecondsSinceEpoch;
    }
    for (final delta in deltas) {
      parameters[at++] = delta;
    }
    for (final part in key) {
      parameters[at++] = part;
    }
    if (expiry != null) {
      parameters[at] = expiry.cutoff(now);
    }
    return parameters;
  }

  /// The values of an upsert of the insert [values] that writes [updates]
  /// over an existing row, in the order of `WriteStatements.upsertUpdating`.
  List<Object?> upsertUpdatingParameters({required List<Object?> values, required U updates}) => [
    ...values,
    ...updates.assignedValues,
    ...updates.deltas,
  ];

  /// The first value [updates] sets that breaks a rule of its field, or
  /// `null`.
  Violation? checkUpdates(U updates) => check(values: updates.assignedValues, columns: updates.assigned);

  /// The columns of [added] whose field has a rule: an addition cannot be
  /// checked before the write, since it adds to the value stored, so the
  /// write returns these columns and checks the sums.
  List<String> ruledColumnsOf(List<String> added) {
    if (_rulesByColumn.isEmpty) return const [];
    return [
      for (final column in added)
        if (_rulesByColumn.containsKey(column)) column,
    ];
  }

  /// The first value of [rows], each one holding [columns] in order, that
  /// breaks a rule of its field, or `null`.
  Violation? checkRows({required List<List<Object?>> rows, required List<String> columns}) {
    for (final row in rows) {
      if (check(values: row, columns: columns) case final violation?) {
        return violation;
      }
    }
    return null;
  }

  /// The first value an update sets, [values] by column, that breaks a
  /// rule of its field, or `null`.
  Violation? checkAssignments(Map<String, Object?> values) {
    if (_rulesByColumn.isEmpty) return null;
    for (final MapEntry(key: column, :value) in values.entries) {
      final rule = _rulesByColumn[column];
      if (rule != null && value != null && !rule.rule.accepts(value)) {
        return Violation(field: FieldName(rule.field), rule: rule.rule);
      }
    }
    return null;
  }
}
