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
import 'package:analyzer/dart/element/type.dart';
import 'package:fiber_database/src/builder/check/package_check.dart';
import 'package:fiber_database/src/builder/check/relation_check.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/model/table_reader.dart';
import 'package:fiber_database/src/builder/read/query/query_reader.dart';
import 'package:fiber_database/src/builder/read/view_reader.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/builder/spec/query/queries_spec.dart';
import 'package:fiber_database/src/builder/spec/seed_spec.dart';
import 'package:fiber_database/src/builder/spec/step_spec.dart';
import 'package:fiber_database/src/builder/spec/view_spec.dart';
import 'package:source_gen/source_gen.dart';

/// Reads the `@Table` models and the `@MigrationStep` functions of the
/// libraries of one package into a [PackageSpec], or stops the build with
/// an [InvalidGenerationSourceError] that says what to change.
final class PackageReader {
  /// The name of the module, the package by default.
  final String module;
  static final RegExp _moduleName = RegExp(r'^[a-z][a-z0-9_]*$');

  /// `Table(`, `MigrationStep(`, `DatabaseView(`, `SqlQuery(` or `Seed(`,
  /// also behind an import prefix, or a `part` directive, whose file may
  /// hold one, read as text before the analyzer resolves the library, which
  /// costs the most in a build.
  static final RegExp _mayDeclare = RegExp(
    r'''\b(Table|MigrationStep|DatabaseView|SqlQuery|Seed)\s*\(|^\s*part\s+['"]''',
    multiLine: true,
  );

  /// A reader of the package whose module is [module].
  const PackageReader(this.module);

  /// Whether the library whose text is [source] may declare a `@Table`
  /// class or a `@MigrationStep` function, in its own file or in one of
  /// its parts.
  static bool mayDeclare(String source) => _mayDeclare.hasMatch(source);

  /// Whether [library] declares a `@Table` or `@DatabaseView` class, a
  /// class of `@SqlQuery` statements, or a `@MigrationStep` or `@Seed`
  /// function, in its own file or in one of its parts.
  static bool declares(LibraryElement library) =>
      library.classes.any(
        (element) =>
            TableReader.table.hasAnnotationOf(element) ||
            checkers.view.hasAnnotationOf(element) ||
            QueryReader.declaresQueries(element),
      ) ||
      library.topLevelFunctions.any(
        (function) => checkers.step.hasAnnotationOf(function) || checkers.seed.hasAnnotationOf(function),
      );

  /// The models and the steps declared in [libraries], in the order of the
  /// libraries, then of their declaration.
  ///
  /// Throws an [InvalidGenerationSourceError] when the module name cannot
  /// prefix a table, or when a model, a step, a relation or a name cannot
  /// be built.
  PackageSpec read(List<LibraryElement> libraries) {
    if (!_moduleName.hasMatch(module) ||
        module == 'app_database' ||
        module == 'sqlite' ||
        module.startsWith('sqlite_')) {
      throw InvalidGenerationSourceError(
        'The tables of the package take the module name $module, which '
        'cannot prefix a table: a module name is lowercase letters, digits '
        'and underscores, starting with a letter, and is neither '
        'app_database nor sqlite, nor starts with sqlite_, which SQLite '
        'keeps for its own tables. '
        'Give the builder another one in build.yaml, with the option module.',
      );
    }
    if (module == 'app' || module.startsWith('app_database_')) {
      throw InvalidGenerationSourceError(
        'The tables of the package take the module name $module, which '
        'overlaps app_database, the name the database keeps for its table '
        'of versions, app_database_modules: the name of one starts the name '
        'of the other, followed by _, so their tables could take the same '
        'names. Give the builder another one in build.yaml, with the option '
        'module.',
      );
    }
    final models = <ModelSpec>[];
    final views = <ViewSpec>[];
    final queryClasses = <ClassElement>[];
    final steps = <int, StepSpec>{};
    final seeds = <TopLevelFunctionElement>[];
    for (final library in libraries) {
      for (final element in library.classes) {
        if (TableReader.table.hasAnnotationOf(element)) {
          models.add(const TableReader().read(element));
        } else if (checkers.view.hasAnnotationOf(element)) {
          views.add(const ViewReader().read(element));
        }
        if (QueryReader.declaresQueries(element)) {
          queryClasses.add(element);
        }
      }
      for (final function in library.topLevelFunctions) {
        final annotation = checkers.step.firstAnnotationOf(function);
        if (annotation != null) {
          _addStep(steps: steps, function: function, annotation: ConstantReader(annotation));
        }
        if (checkers.seed.hasAnnotationOf(function)) {
          seeds.add(function);
        }
      }
    }
    final queries = <QueriesSpec>[for (final element in queryClasses) const QueryReader().read(element: element)];
    final package = PackageSpec(
      module: module,
      models: models,
      steps: steps,
      views: views,
      queries: queries,
      seeds: [for (final function in seeds) _seed(function: function, models: models)],
    );
    checkRelations(package);
    checkPackage(package);
    return package;
  }

  static SeedSpec _seed({required TopLevelFunctionElement function, required List<ModelSpec> models}) {
    final name = function.name ?? '';
    final version = ConstantReader(checkers.seed.firstAnnotationOf(function)).read('version').intValue;
    Never refuse(String reason) =>
        throw InvalidGenerationSourceError('@Seed($version) on $name $reason.', element: function);
    if (!function.isPublic || function.formalParameters.isNotEmpty) {
      refuse(
        'goes on a public top-level function that takes no parameter: '
        'write `List<NoteDraft> $name()`',
      );
    }
    final source = function.library.firstFragment.source.contents.data;
    final declared = RegExp('List\\s*<\\s*(\\w+)\\s*>\\s+${RegExp.escape(name)}\\s*\\(').firstMatch(source)?[1];
    final target = models
        .where((model) => model.draftName == declared || (!model.isDraftUsed && model.className == declared))
        .firstOrNull;
    if (target == null) {
      refuse(
        'answers ${declared == null ? 'no List' : 'a List<$declared>'}: a '
        'seed answers a List of the drafts of one table, such as '
        'List<NoteDraft>, or of its models for a table without draft',
      );
    }
    if (version < 1) {
      refuse('names no version: the versions start at 1');
    }
    return SeedSpec(name: name, libraryUri: '${function.library.uri}', version: version, target: target.className);
  }

  static void _addStep({
    required Map<int, StepSpec> steps,
    required TopLevelFunctionElement function,
    required ConstantReader annotation,
  }) {
    final name = function.name ?? '';
    final version = annotation.read('version').intValue;
    final parameters = function.formalParameters;
    final isChange =
        function.isPublic &&
        function.returnType is VoidType &&
        parameters.length == 1 &&
        parameters.single.isRequiredPositional &&
        parameters.single.type.element?.name == 'CommonDatabase';
    if (!isChange) {
      throw InvalidGenerationSourceError(
        '@MigrationStep($version) goes on a public top-level function that '
        'takes the database: write `void $name(CommonDatabase database)`.',
        element: function,
      );
    }
    if (version < 2) {
      throw InvalidGenerationSourceError(
        '@MigrationStep($version) on $name is refused: version 1 creates the '
        'tables from the models, so a step written by hand starts at '
        'version 2.',
        element: function,
      );
    }
    if (steps[version] case final other?) {
      throw InvalidGenerationSourceError(
        'The package has two steps for version $version, ${other.name} and '
        '$name: keep one.',
        element: function,
      );
    }
    if (steps.values.any((step) => step.name == name)) {
      throw InvalidGenerationSourceError(
        'The package has two @MigrationStep functions named $name, which the '
        'generated tables cannot import together: rename one of them.',
        element: function,
      );
    }
    steps[version] = StepSpec(name: name, libraryUri: '${function.library.uri}');
  }
}
