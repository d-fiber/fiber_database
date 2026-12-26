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

import 'package:collection/collection.dart';
import 'package:fiber_database/src/annotation/key/key_generation.dart';
import 'package:fiber_database/src/builder/columns/table_columns.dart';
import 'package:fiber_database/src/builder/plan/rename_plan.dart';
import 'package:fiber_database/src/builder/plan/schema_plan.dart';
import 'package:fiber_database/src/builder/read/field/default_reader.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/model/stamp.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/schema/comparison/column_fill.dart';
import 'package:fiber_database/src/schema/comparison/migration_draft.dart';
import 'package:fiber_database/src/schema/comparison/schema_comparison.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:fiber_database/src/schema/table/view_schema.dart';
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:fiber_database/src/schema/version/schema_step.dart';
import 'package:fiber_database/src/schema/version/schema_version.dart';
import 'package:source_gen/source_gen.dart';

/// Compares the models of a package with the last version of its history,
/// and decides what this build records.
///
/// With no history, version 1 creates every table. When the models equal
/// the last version, nothing is recorded. When they only add (a table, a
/// list, a nullable column or relation, a column with a default, an
/// index), the next version runs the statements that add them. A step
/// written by hand with `@MigrationStep` for the next version is recorded
/// in its place, whatever changed. Any other change stops the build, with
/// the step to write.
final class SchemaPlanner {
  /// The package and its models.
  final PackageSpec package;

  /// The published versions read from [file], or `null` when the module
  /// has none yet.
  final ModuleHistory? published;

  /// The history file, relative to the package.
  final String file;

  /// Whether a table removed from the models is dropped with its rows, from
  /// the builder option `allow_drop_tables`.
  final bool isDropTablesAllowed;

  /// The planner of [package], whose published versions [published] are
  /// kept in the history file [file], relative to the package; a removed
  /// table is dropped with its rows when [isDropTablesAllowed].
  const SchemaPlanner({
    required this.package,
    required this.published,
    required this.file,
    this.isDropTablesAllowed = false,
  });

  /// The tables the models declare now.
  List<TableSchema> get currentTables => TableColumns(package).tables;

  String get _module => package.module;

  /// The versions of the module, the one this build records included.
  ///
  /// Throws an [InvalidGenerationSourceError] when the history has a gap,
  /// when a recorded step written by hand is missing, when a step written
  /// by hand comes before any published version, or when the models
  /// changed in a way that needs a step written by hand.
  SchemaPlan plan() {
    final history = _checkedHistory();
    final current = currentTables;
    final views = currentViews;
    final next = history.length + 1;
    final seeds = _seedsFor(next);
    final manual = package.steps[next]?.name;
    if (history.isEmpty) {
      final step = SqlSchemaStep([
        for (final table in current) ...table.createStatements,
        for (final view in views) view.createSql,
      ]);
      return _recording(history: history, step: step, tables: current, views: views, seeds: seeds);
    }
    if (manual != null) {
      return _recording(history: history, step: CodeSchemaStep(manual), tables: current, views: views, seeds: seeds);
    }
    final last = history.last;
    final renames = RenamePlan.of(package: package, previous: last.tables);
    final draft = MigrationDraft.of(
      SchemaComparison(
        module: _module,
        previous: renames.tables,
        current: current,
        fills: _fills(renames.tables),
        unwritten: _unwritten,
        isDroppingRemovedTables: isDropTablesAllowed,
      ).differences,
    );
    final isViewChanged = !const ListEquality<ViewSchema>().equals(last.views, views);
    if (draft.isEmpty && renames.statements.isEmpty && !isViewChanged && seeds.isEmpty) {
      return SchemaPlan(
        history: ModuleHistory(module: _module, versions: history),
        isChanged: false,
      );
    }
    if (!draft.isAutomatic) {
      throw InvalidGenerationSourceError(_refusal(last: last, notes: draft.notes, next: next));
    }
    final tableStatements = [...renames.statements, ...draft.statements];
    final isRebuildingViews = isViewChanged || tableStatements.isNotEmpty;
    return _recording(
      history: history,
      step: SqlSchemaStep([
        if (isRebuildingViews)
          for (final view in last.views) view.dropSql,
        ...tableStatements,
        if (isRebuildingViews)
          for (final view in views) view.createSql,
      ]),
      tables: current,
      views: views,
      seeds: seeds,
    );
  }

  /// By table, the value the rows already stored take in a column the
  /// table keeps, added required to a table of [previous]: the time of the
  /// other stamp when the table had one, else the time of the migration,
  /// and 1 for a `@Version`.
  Map<String, Map<String, ColumnFill>> _fills(List<TableSchema> previous) {
    final before = {for (final table in previous) table.name: table};
    const now = ColumnFill(sql: DefaultReader.nowSql, what: 'the time of the migration');
    ColumnFill timeOf({required TableSchema? table, required ValueField? other, required Stamp stamp}) {
      if (other == null || table?.column(other.column) == null) return now;
      final annotation = stamp == Stamp.createdAt ? 'CreatedAt' : 'UpdatedAt';
      return ColumnFill(
        sql: 'COALESCE(${sqlIdentifier.quote(other.column)}, ${now.sql})',
        what: 'the time of their @$annotation ${other.column}',
      );
    }

    return {
      for (final model in package.models)
        model.tableIn(_module): {
          if (model.stampField(Stamp.createdAt) case final field?)
            field.column: timeOf(
              table: before[model.tableIn(_module)],
              other: model.stampField(Stamp.updatedAt),
              stamp: Stamp.updatedAt,
            ),
          if (model.stampField(Stamp.updatedAt) case final field?)
            field.column: timeOf(
              table: before[model.tableIn(_module)],
              other: model.stampField(Stamp.createdAt),
              stamp: Stamp.createdAt,
            ),
          if (model.versionField case final field?)
            field.column: const ColumnFill(sql: '1', what: '1, as a row written once'),
        },
    };
  }

  /// By table, the columns the generated inserts leave out, whose default
  /// the database writes: the key SQLite gives and the hidden column of
  /// the trash. The tables of the lists write every column.
  Map<String, Set<String>> get _unwritten {
    final columns = TableColumns(package);
    return {
      for (final model in package.models)
        model.tableIn(_module): columns
            .tableOf(model)
            .columns
            .map((column) => column.name)
            .toSet()
            .difference(_written(model: model, columns: columns)),
    };
  }

  static Set<String> _written({required ModelSpec model, required TableColumns columns}) => {
    for (final column in columns.ofFields(fields: model.draftFields, prefix: '', receiver: 'value')) column.schema.name,
    for (final stamp in Stamp.values)
      if (model.stampField(stamp) case final field?) field.column,
    if (model.versionField case final field?) field.column,
    if (model.keyGeneration == KeyGeneration.uuid || model.keyGeneration == KeyGeneration.ulid) model.key.column,
  };

  /// The views the models declare now.
  List<ViewSchema> get currentViews =>
      package.views.map((view) => ViewSchema(name: view.viewIn(_module), query: view.query)).toList();

  List<String> _seedsFor(int version) => [
    for (final seed in package.seeds)
      if (seed.version == version) seed.name,
  ];

  SchemaPlan _recording({
    required List<SchemaVersion> history,
    required SchemaStep step,
    required List<TableSchema> tables,
    required List<ViewSchema> views,
    required List<String> seeds,
  }) => SchemaPlan(
    history: ModuleHistory(
      module: _module,
      versions: [
        ...history,
        SchemaVersion(version: history.length + 1, step: step, tables: tables, views: views, seeds: seeds),
      ],
    ),
    isChanged: true,
  );

  List<SchemaVersion> _checkedHistory() {
    final published = this.published;
    final steps = package.steps;
    if (published == null) {
      if (package.seeds.where((seed) => seed.version > 1).firstOrNull case final seed?) {
        throw InvalidGenerationSourceError(
          '${seed.name} is a @Seed(${seed.version}), but $file holds no '
          'version of $_module, so this build records version 1: give it '
          'the version 1.',
        );
      }
      if (steps.isNotEmpty) {
        final MapEntry(key: version, value: step) = steps.entries.first;
        throw InvalidGenerationSourceError(
          '${step.name} is a @MigrationStep($version), but $file holds no '
          'version of $_module, so this build would record version 1 from '
          'the models: a step written by hand follows a published version. '
          'Restore $file from the history of the code, or remove the step '
          'when the package was never published.',
        );
      }
      return const [];
    }
    final sorted = published.versions;
    for (var index = 0; index < sorted.length; index++) {
      final version = sorted[index];
      if (version.version != index + 1) {
        throw InvalidGenerationSourceError(
          'The history of $_module in $file skips version ${index + 1}: a '
          'published version is never removed, restore the file from the '
          'history of the code.',
        );
      }
      final manual = steps[version.version]?.name;
      switch (version.step) {
        case CodeSchemaStep(:final method) when manual != method:
          throw InvalidGenerationSourceError(
            'Version ${version.version} of $_module runs $method, recorded in '
            '$file, which is no @MigrationStep(${version.version}) of the '
            'package anymore: a published step is never changed nor removed, '
            'put it back.',
          );
        case SqlSchemaStep() when manual != null:
          throw InvalidGenerationSourceError(
            '$manual is a @MigrationStep(${version.version}), but version '
            '${version.version} of $_module was already recorded from the '
            'models in $file, and a published step never changes: give it the '
            'version ${sorted.length + 1}.',
          );
        case CodeSchemaStep():
        case SqlSchemaStep():
          break;
      }
    }
    for (final MapEntry(key: version, value: step) in steps.entries) {
      if (version > sorted.length + 1) {
        throw InvalidGenerationSourceError(
          '${step.name} is a @MigrationStep($version), but $_module is at '
          'version ${sorted.length}, so its next step is version '
          '${sorted.length + 1}: give it that version.',
        );
      }
    }
    for (final seed in package.seeds) {
      if (seed.version > sorted.length + 1) {
        throw InvalidGenerationSourceError(
          '${seed.name} is a @Seed(${seed.version}), but $_module is at '
          'version ${sorted.length}, so its next version is '
          '${sorted.length + 1}: give it that version.',
        );
      }
      if (seed.version <= sorted.length && !sorted[seed.version - 1].seeds.contains(seed.name)) {
        throw InvalidGenerationSourceError(
          '${seed.name} is a @Seed(${seed.version}), but version '
          '${seed.version} of $_module was already published without it, '
          'and a published version never changes: give it the version '
          '${sorted.length + 1}.',
        );
      }
    }
    for (final version in sorted) {
      for (final name in version.seeds) {
        final seed = package.seeds.where((seed) => seed.name == name);
        if (seed.isEmpty || seed.single.version != version.version) {
          throw InvalidGenerationSourceError(
            'Version ${version.version} of $_module inserts the rows of '
            '$name, recorded in $file, which is no @Seed(${version.version}) '
            'of the package anymore: a published seed is never changed nor '
            'removed, put it back.',
          );
        }
      }
    }
    return sorted;
  }

  String _refusal({required SchemaVersion last, required List<String> notes, required int next}) =>
      'The tables of $_module changed since version ${last.version} ($file) '
      'in a way the builder does not migrate on its own:\n'
      '${notes.map((note) => '- $note').toList().join('\n')}\n'
      'Each of these changes could lose or misread the rows already stored '
      'on the devices that run version ${last.version}. Write version $next '
      'by hand: add to a library of the package\n'
      '\n'
      '  @MigrationStep($next)\n'
      '  void migrateTo$next(CommonDatabase database) {\n'
      "    database.execute('...');\n"
      '  }\n'
      '\n'
      'whose statements bring the tables of version ${last.version} to the '
      'models, then build again: the builder records it as version $next in '
      '$file and never changes it after.';
}
