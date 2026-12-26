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

import 'dart:io';

import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:fiber_database/src/builder/history/history_source.dart';
import 'package:fiber_database/src/builder/module/table_modules.dart';
import 'package:fiber_database/src/builder/plan/package_planner.dart';
import 'package:fiber_database/src/builder/read/package_reader.dart';
import 'package:fiber_database/src/builder/write/generated_format.dart';
import 'package:fiber_database/src/builder/write/tables_writer.dart';
import 'package:glob/glob.dart';
import 'package:source_gen/source_gen.dart';

/// Writes `lib/gen/database/tables.g.dart`, the tables of every `@Table`
/// model of the package, and appends the next version to the history of
/// the package when its models changed.
///
/// The models of a package form one module, named after the package or
/// after the option `module` of the builder. Its history,
/// `lib/gen/database/schema.g.dart`, is committed with the code and must
/// outlive every build, so it is written straight to the package folder
/// rather than as a build output that a clean would delete. A package
/// without any `@Table` model writes nothing.
///
/// With the option `modules`, the package holds several modules instead,
/// each one the models of its own folder: the module `jobs` writes
/// `lib/gen/database/jobs.tables.g.dart` and keeps its history in
/// `lib/gen/database/jobs.schema.g.dart`. A model outside every folder
/// stops the build.
///
/// A history that an earlier version of the builder left elsewhere, such
/// as `lib/database.schema.g.dart`, while `lib/gen/database/` holds none,
/// stops the build with the `git mv` that moves it: a build that went on
/// would start a second history at version 1.
final class TablesBuilder implements Builder {
  /// The modules of the package, from the options `module` and `modules`.
  final TableModules modules;

  /// Whether a table removed from the models is dropped with its rows, from
  /// the option `allow_drop_tables`.
  final bool isDropTablesAllowed;

  /// The builder of the tables of [modules]; a removed table is dropped
  /// with its rows when [isDropTablesAllowed].
  const TablesBuilder({required this.modules, this.isDropTablesAllowed = false});

  @override
  Map<String, List<String>> get buildExtensions => {
    r'$lib$': modules.modules.map((module) => module.tablesFile).toList(),
  };

  @override
  Future<void> build(BuildStep buildStep) async {
    final package = buildStep.inputId.package;
    final ids = await buildStep.findAssets(Glob('lib/**.dart')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final libraries = modules.modules.map((_) => <LibraryElement>[]).toList();
    for (final id in ids) {
      if (id.path.endsWith('.g.dart') ||
          !PackageReader.mayDeclare(await buildStep.readAsString(id)) ||
          !await buildStep.resolver.isLibrary(id)) {
        continue;
      }
      final library = await buildStep.resolver.libraryFor(id);
      final module = modules.moduleOf(id.path);
      if (module == null) {
        if (PackageReader.declares(library)) {
          throw InvalidGenerationSourceError(modules.strayRefusal(id.path));
        }
        continue;
      }
      libraries[modules.modules.indexOf(module)].add(library);
    }
    final paths = ids.map((id) => id.path).toList();
    for (var index = 0; index < modules.modules.length; index++) {
      await _buildModule(
        buildStep: buildStep,
        package: package,
        module: modules.modules[index],
        libraries: libraries[index],
        paths: paths,
      );
    }
  }

  /// Writes the tables of [module] of [package], whose models are declared
  /// in [libraries], and records their next version when they changed;
  /// [paths] are the libraries of the `lib` folder of the package.
  Future<void> _buildModule({
    required BuildStep buildStep,
    required String package,
    required TableModule module,
    required List<LibraryElement> libraries,
    required List<String> paths,
  }) async {
    final spec = PackageReader(module.name ?? package).read(libraries);
    final historyId = AssetId(package, module.historyFile);
    final isHistoryPresent = await buildStep.canRead(historyId);
    if (!isHistoryPresent) {
      final formers = module.formerHistories(paths);
      if (formers.isNotEmpty) {
        throw InvalidGenerationSourceError(module.historyLeftBehind(package: package, formers: formers, paths: paths));
      }
    }
    if (spec.models.isEmpty && !isHistoryPresent) return;
    final languageVersion = await languageVersionOf(buildStep);
    final plan = planPackage(
      package: spec,
      history: isHistoryPresent
          ? HistorySource(
              library: await buildStep.resolver.libraryFor(historyId),
              source: await buildStep.readAsString(historyId),
            )
          : null,
      file: module.historyFile,
      languageVersion: languageVersion,
      isDropTablesAllowed: isDropTablesAllowed,
    );
    if (plan.file case final history?) {
      _record(package: package, file: module.historyFile, code: history);
    }
    await buildStep.writeAsString(
      AssetId(package, 'lib/${module.tablesFile}'),
      writeTables(
        package: spec,
        history: plan.history,
        languageVersion: languageVersion,
        historyFile: module.historyFile,
      ),
    );
  }

  /// Writes [code] to [file], the history file of a module of the package
  /// being built, relative to it.
  ///
  /// Throws an [InvalidGenerationSourceError] when [package] is not the
  /// package being built, whose folder this build cannot write.
  static void _record({required String package, required String file, required String code}) {
    final pubspec = File('pubspec.yaml');
    final isRoot =
        pubspec.existsSync() &&
        RegExp('^name:\\s*$package\\s*\$', multiLine: true).hasMatch(pubspec.readAsStringSync());
    if (!isRoot) {
      throw InvalidGenerationSourceError(
        'The tables of the package $package changed, and their history is '
        'recorded in that package only: run the build in its folder.',
      );
    }
    File(file)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(code);
  }
}
