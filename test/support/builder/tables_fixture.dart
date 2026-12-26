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
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:path/path.dart' as p;
import 'package:source_gen/source_gen.dart';

import 'analysis.dart';
import 'tables_generation.dart';

/// What the builder made of the files of one scenario.
final class TablesOutcome {
  /// The message the build stopped with, `null` when it went through.
  final String? error;

  /// The generated file of the scenario, `null` when the build stopped.
  final String? code;

  /// The compile errors of the scenario, its generated file and its usage.
  final List<String> compileErrors;

  /// The versions this build recorded, as `v2`.
  final List<String> recorded;

  /// Every version of the tables, `null` when the build stopped or found
  /// no model.
  final ModuleHistory? history;

  /// The outcome of a build that stopped with [error], or wrote [code].
  const TablesOutcome({
    required this.error,
    required this.code,
    required this.compileErrors,
    required this.recorded,
    this.history,
  });

  @override
  String toString() => 'error: $error\ncompile errors: ${compileErrors.join('\n')}\n$code';
}

/// A package `app` on disk, resolved by the analyzer with the real
/// `database` and Flutter, in which each scenario writes its models in
/// a folder of its own and runs the builder on them as on a package of its
/// own, the history file kept between two builds of the same scenario as
/// in a real package.
final class TablesFixture {
  /// The folder of the package.
  final String root;
  final AnalysisContext _context;

  TablesFixture._({required this.root, required this._context});

  /// A new package in the temporary folder.
  static Future<TablesFixture> create() async {
    final root = (await Directory.systemTemp.createTemp('tables_fixture')).resolveSymbolicLinksSync();
    final packages = [
      ...databasePackages(),
      {'name': 'app', 'rootUri': '../', 'packageUri': 'lib/'},
    ];
    File(p.join(root, '.dart_tool', 'package_config.json'))
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({'configVersion': 2, 'packages': packages}));
    File(p.join(root, 'pubspec.yaml')).writeAsStringSync('name: app\n');
    Directory(p.join(root, 'lib')).createSync();
    return TablesFixture._(
      root: root,
      context: analysisContextOf(root: root, packages: packages),
    );
  }

  /// Deletes the package.
  void dispose() => Directory(root).deleteSync(recursive: true);

  /// The history file of the tables of [scenario].
  File historyOf(String scenario) => File(historyPathIn(p.join(root, 'lib', scenario)));

  /// The generated file of the tables of [scenario], as text.
  String tablesText(String scenario) =>
      File(p.join(root, 'lib', scenario, 'database.tables.g.dart')).readAsStringSync();

  /// The history file of the tables of [scenario], as text.
  String historyText(String scenario) => historyOf(scenario).readAsStringSync();

  /// Writes [text] as the history file of [scenario], as a developer who
  /// edits it by hand would.
  void editHistory({required String scenario, required String text}) {
    final file = historyOf(scenario)..writeAsStringSync(text);
    _context.changeFile(file.path);
  }

  /// Writes [files] (paths relative to `lib/<scenario>/`) and runs the
  /// builder on them, the module [module]. [usage], when given, is a
  /// library checked with the generated code, which may import every file
  /// of the scenario. [isDropTablesAllowed] is the builder option
  /// `allow_drop_tables`.
  Future<TablesOutcome> build({
    required String scenario,
    required Map<String, String> files,
    String? usage,
    String module = 'notes',
    bool isDropTablesAllowed = false,
  }) async {
    final folder = p.join(root, 'lib', scenario);
    for (final MapEntry(:key, :value) in files.entries) {
      _write(path: p.normalize(p.join(folder, key)), content: value);
    }
    await _context.applyPendingFileChanges();
    try {
      final built = await buildTables(
        context: _context,
        root: root,
        folder: folder,
        module: module,
        isDropTablesAllowed: isDropTablesAllowed,
      );
      if (usage != null) {
        _write(path: p.join(folder, 'usage.dart'), content: usage);
      }
      await _context.applyPendingFileChanges();
      return TablesOutcome(
        error: null,
        code: built.code,
        compileErrors: [
          for (final path in [
            ...files.keys.map((file) => p.normalize(p.join(folder, file))),
            if (built.history != null) built.generatedPath,
            if (usage != null) p.join(folder, 'usage.dart'),
          ])
            ...await compileErrorsOf(context: _context, path: path),
        ],
        recorded: built.added.map((version) => 'v${version.version}').toList(),
        history: built.history,
      );
    } on InvalidGenerationSourceError catch (error) {
      return TablesOutcome(error: error.message, code: null, compileErrors: const [], recorded: const []);
    }
  }

  /// Writes [source] as [file] (relative to `lib/<scenario>/`) and answers
  /// its library, resolved as the builder resolves it.
  Future<LibraryElement> library({required String scenario, required String file, required String source}) async {
    final path = p.normalize(p.join(root, 'lib', scenario, file));
    _write(path: path, content: source);
    await _context.applyPendingFileChanges();
    final result = await _context.currentSession.getResolvedLibrary(path);
    return (result as ResolvedLibraryResult).element;
  }

  void _write({required String path, required String content}) {
    File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
    _context.changeFile(path);
  }
}
