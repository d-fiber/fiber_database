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

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:fiber_database/src/builder/history/history_source.dart';
import 'package:fiber_database/src/builder/plan/package_planner.dart';
import 'package:fiber_database/src/builder/read/package_reader.dart';
import 'package:fiber_database/src/builder/write/tables_writer.dart';
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:fiber_database/src/schema/version/schema_version.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

/// The language version of this package, which `dart format` follows: the
/// generated fixtures are formatted with it so the format check of the CI
/// leaves them as they are.
final Version _languageVersion = _readLanguageVersion();

/// The tables of one folder built: their generated file, and the versions
/// this build recorded in their history file.
final class BuiltTables {
  /// The absolute path of the folder.
  final String folder;

  /// The generated `database.tables.g.dart`, empty when the folder holds
  /// no model.
  final String code;

  /// The versions recorded by this build.
  final List<SchemaVersion> added;

  /// Every version of the tables, the ones recorded by this build included,
  /// or `null` when the folder holds no model.
  final ModuleHistory? history;

  /// The tables of [folder], whose generated code is [code].
  const BuiltTables({required this.folder, required this.code, required this.added, required this.history});

  /// The absolute path of the generated file.
  String get generatedPath => p.join(folder, 'database.tables.g.dart');

  /// The absolute path of the history file.
  String get historyPath => historyPathIn(folder);
}

/// The history file of the tables of [folder].
String historyPathIn(String folder) => p.join(folder, 'database.schema.g.dart');

/// Runs the builder, as `build_runner` runs it on a package, on the
/// libraries of [folder] (absolute), the module [module], in the package
/// at [root] analysed by [context]: it reads the history of the folder,
/// appends the next version when the models changed, and writes the
/// generated file.
///
/// When [isWriting] is `false`, nothing is written to disk. [isDropTablesAllowed]
/// is the builder option `allow_drop_tables`.
Future<BuiltTables> buildTables({
  required AnalysisContext context,
  required String root,
  required String folder,
  required String module,
  bool isWriting = true,
  bool isDropTablesAllowed = false,
}) async {
  final paths = [
    for (final entity in Directory(folder).listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.dart') &&
          !entity.path.endsWith('.g.dart') &&
          p.basename(entity.path) != 'usage.dart')
        entity.path,
  ]..sort();
  final libraries = <LibraryElement>[];
  for (final path in paths) {
    if (!PackageReader.mayDeclare(File(path).readAsStringSync())) continue;
    final result = await context.currentSession.getResolvedLibrary(path);
    if (result is ResolvedLibraryResult) {
      libraries.add(result.element);
    }
  }
  final spec = PackageReader(module).read(libraries);
  final historyPath = historyPathIn(folder);
  if (spec.models.isEmpty && !File(historyPath).existsSync()) {
    return BuiltTables(folder: folder, code: '', added: const [], history: null);
  }
  final historyResult = File(historyPath).existsSync()
      ? await context.currentSession.getResolvedLibrary(historyPath)
      : null;
  final plan = planPackage(
    package: spec,
    history: historyResult is ResolvedLibraryResult
        ? HistorySource(library: historyResult.element, source: File(historyPath).readAsStringSync())
        : null,
    file: p.posix.joinAll(p.split(p.relative(historyPath, from: root))),
    languageVersion: _languageVersion,
    isDropTablesAllowed: isDropTablesAllowed,
  );
  if (plan.file case final history? when isWriting) {
    File(historyPath).writeAsStringSync(history);
    context.changeFile(historyPath);
  }
  final built = BuiltTables(
    folder: folder,
    code: _relativeImports(
      code: writeTables(package: spec, history: plan.history, languageVersion: _languageVersion),
      folder: folder,
    ),
    added: plan.added,
    history: plan.history,
  );
  if (isWriting) {
    File(built.generatedPath).writeAsStringSync(built.code);
    context.changeFile(built.generatedPath);
    await context.applyPendingFileChanges();
  }
  return built;
}

/// [code] whose imports of files outside of a package, as the libraries of
/// the tests are, are relative to [folder].
String _relativeImports({required String code, required String folder}) => code.replaceAllMapped(
  RegExp("import 'file://([^']+)';"),
  (match) =>
      "import '${p.posix.joinAll(p.split(p.relative(Uri.parse('file://${match[1]}').toFilePath(), from: folder)))}';",
);

/// Reads the language version of fiber_database in the package config of
/// the folder the tests run from, the root of the package.
Version _readLanguageVersion() {
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map<String, Object?>;
  final packages = (config['packages']! as List<Object?>).cast<Map<String, Object?>>();
  final own = packages.firstWhere((package) => package['name'] == 'fiber_database');
  final parts = (own['languageVersion']! as String).split('.');
  return Version(int.parse(parts[0]), int.parse(parts[1]), 0);
}
