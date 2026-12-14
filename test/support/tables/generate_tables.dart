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

import 'package:path/path.dart' as p;

import '../builder/analysis.dart';
import '../builder/tables_generation.dart';

/// The folders of the tables of the tests, relative to the package, each
/// one built as a package of its own, by the name of its module.
const Map<String, String> tablesFolders = {
  'notes': 'test/support/tables/notes',
  'stress': 'test/support/tables/stress',
  'library': 'test/support/tables/library',
  'catalog': 'test/support/tables/catalog',
};

/// Runs the builder on the tables of the tests, as `build_runner` runs it
/// on a package, after a change of the builder or of the models:
/// `dart run test/support/tables/generate_tables.dart`, or with the
/// names of the modules to build.
///
/// It appends a version to `database.schema.g.dart` when the models of a
/// folder changed, and writes its `database.tables.g.dart` again.
Future<void> main(List<String> modules) async {
  final root = Directory.current.path;
  final context = analysisContextOf(root: root, packages: databasePackages());
  for (final MapEntry(key: module, value: folder) in tablesFolders.entries) {
    if (modules.isNotEmpty && !modules.contains(module)) continue;
    final built = await buildTables(context: context, root: root, folder: p.join(root, folder), module: module);
    stdout.writeln(
      '$folder: '
      '${built.added.map((version) => 'v${version.version}').join(', ')}',
    );
  }
}
