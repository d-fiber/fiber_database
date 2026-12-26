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

import 'package:fiber_database/src/builder/check/read_tables.dart';
import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/columns/table_columns.dart';
import 'package:fiber_database/src/builder/history/history_file.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:source_gen/source_gen.dart';

/// The generated library of the tables of a package as it is being
/// written: the package and its history, the columns of its tables, the
/// code written so far, and what several sections of the library ask of
/// its models.
final class TablesCode {
  /// The tables each view query and each `@SqlQuery` statement reads, by
  /// its SQL, as SQLite plans it on the tables of the last version.
  late final Map<String, List<String>> readTables = readTablesOf(
    version: history.versions.last,
    statements: {
      for (final view in package.views) view.query,
      for (final queries in package.queries)
        for (final method in queries.methods) method.sql,
    },
  );

  /// What the builder read of the models of the package.
  final PackageSpec package;

  /// Every version of the tables, the one this build recorded included.
  final ModuleHistory history;

  /// The columns of the tables, in the order the generated code reads and
  /// writes them.
  final TableColumns columns;

  /// The code written so far.
  final StringBuffer code = StringBuffer();
  final Map<String, int> _widths = {};
  late final Set<String> _referenced = {
    for (final model in package.models)
      for (final ref in model.refs) ref.target,
  };
  late final Set<String> _nullableTargets = () {
    final targets = {
      for (final model in package.models)
        for (final relation in model.relations)
          if (relation.isNullable) relation.target,
    };
    final pending = [...targets];
    while (pending.isNotEmpty) {
      for (final relation in model(pending.removeLast()).relations) {
        if (targets.add(relation.target)) pending.add(relation.target);
      }
    }
    return targets;
  }();

  /// The history file of the tables, relative to the package.
  final String historyFile;

  /// The library of the tables of [package], whose versions are [history],
  /// recorded in [historyFile].
  TablesCode({required this.package, required this.history, this.historyFile = historyPath})
    : columns = TableColumns(package);

  /// The model of the class [className], which the checks of the package
  /// guarantee exists.
  ModelSpec model(String className) => package.model(className)!;

  /// Whether a `Ref` field of a model refers to the model [className].
  bool isReferenced(String className) => _referenced.contains(className);

  /// Whether a nullable relation of a model points to the model
  /// [className], or to a model that relates to it: its columns may then
  /// read no row.
  bool isNullableTarget(String className) => _nullableTargets.contains(className);

  /// The embedded objects of the models a row may not hold, by their
  /// class, whose typed columns may read no row.
  Map<String, EmbeddedField> get optionalEmbedded {
    final found = <String, EmbeddedField>{};
    void walk(List<FieldSpec> fields) {
      for (final field in fields.whereType<EmbeddedField>()) {
        found.putIfAbsent(field.className, () => field);
        walk(field.fields);
      }
    }

    for (final model in package.models) {
      if (isNullableTarget(model.className)) walk(model.fields);
    }
    return found;
  }

  /// The type arguments of the table of [model]: the model, its key, its
  /// typed columns, its typed updates and its draft.
  String generics(ModelSpec model) =>
      '${model.className}, ${model.keyTypeCode}, ${model.whereName}, '
      '${model.updatesName}, ${model.draftName}';

  /// How many columns a read of [model] selects: its own, then those of
  /// each related row, deep ones included.
  int width(ModelSpec model) => _widths[model.className] ??=
      columns.of(model).length +
      model.relations
          .map((relation) => width(this.model(relation.target)))
          .toList()
          .fold(0, (sum, width) => sum + width);

  /// The type of [field] as its declaration writes it.
  String typeOf(FieldSpec field) => switch (field) {
    ValueField(:final type) => type.declaration,
    RefField(:final target, :final isNullable) => 'db.Ref<$target>${isNullable ? '?' : ''}',
    RelationField(:final target, :final isNullable) => isNullable ? '$target?' : target,
    ListField(:final target) => 'List<$target>',
    EmbeddedField(:final className) => className,
  };

  /// The type of the key [field] holds, for a key of several columns.
  ///
  /// The checks of the models keep a list and an embedded object out of a
  /// key, so such a [field] stops the build as an error of the builder.
  FieldType keyTypeOf(FieldSpec field) => switch (field) {
    ValueField(:final type) => type,
    KeyHolderField(:final target) => model(target).key.type,
    ListField() || EmbeddedField() => throw InvalidGenerationSourceError(
      'The field ${field.name} is part of a key, which a list or an '
      'embedded object cannot be.',
    ),
  };

  /// The declaration of the typed column [name] of a value of [type], kept
  /// in [column], in a class of columns whose `where` is `R`.
  String valueColumn({required String name, required String column, required FieldType type}) {
    final family = _ColumnFamily.of(type);
    final isNullable = type.isNullable;
    return 'late final db.${isNullable ? 'Nullable' : ''}${family.className}<R, '
        '${type.code}> $name = '
        '${isNullable ? 'nullable${upperFirst(family.factory)}' : family.factory}'
        "(name: '$column', "
        'encode: (${type.declaration} value) => ${type.writeCode('value')}, '
        'decode: ${type.decoderCode});';
  }
}

/// The family of the typed column of a value, which decides the conditions
/// it takes.
enum _ColumnFamily {
  /// A text, which takes the text matches.
  text(className: 'StringField', factory: 'stringField'),

  /// A value with an order, which takes the comparisons.
  ordered(className: 'OrderedField', factory: 'orderedField'),

  /// Any other value, which takes the equality only.
  equality(className: 'Field', factory: 'equalityField');

  /// The class of the typed column, without its `Nullable` prefix.
  final String className;

  /// The method of `Columns` that creates it.
  final String factory;

  const _ColumnFamily({required this.className, required this.factory});

  /// The family of a column of [type].
  static _ColumnFamily of(FieldType type) => switch (type.kind) {
    ValueKind.text when type.converter == null => text,
    _ when type.isOrdered => ordered,
    _ => equality,
  };
}
