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
import 'package:fiber_database/src/builder/check/sql_probe.dart';
import 'package:fiber_database/src/builder/history/history_reader.dart';
import 'package:fiber_database/src/builder/history/history_source.dart';
import 'package:fiber_database/src/builder/history/history_writer.dart';
import 'package:fiber_database/src/builder/plan/package_plan.dart';
import 'package:fiber_database/src/builder/plan/schema_planner.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:source_gen/source_gen.dart';

/// Plans the build of [package], whose history file, relative to the
/// package, is [file] and holds [history], `null` when the file does not
/// exist. The history is written for a package whose language version is
/// [languageVersion].
///
/// The history file is written again when this build records a version,
/// and also when its text is not the one the builder writes for the same
/// versions, such as a file written before the package was renamed from
/// app_database: its versions stay, only its text follows the builder.
///
/// Throws an [InvalidGenerationSourceError] when the history file cannot be
/// read, when it holds the history of another module, or when the models
/// cannot be planned.
PackagePlan planPackage({
  required PackageSpec package,
  required HistorySource? history,
  required String file,
  required Version languageVersion,
  bool isDropTablesAllowed = false,
}) {
  final published = history == null ? null : readHistory(library: history.library, source: history.source, file: file);
  if (published != null && published.module != package.module) {
    throw InvalidGenerationSourceError(
      '$file holds the versions of the module ${published.module}, not of '
      '${package.module}: a module never changes its name once published. '
      'Give the builder the module name ${published.module} in build.yaml, '
      'with the option module.',
    );
  }
  final publishedTables = published?.versions.lastOrNull?.tables ?? const [];
  if (package.models.isEmpty && !isDropTablesAllowed && publishedTables.isNotEmpty) {
    throw InvalidGenerationSourceError(
      _droppedRefusal(
        file: file,
        module: package.module,
        version: published!.versions.length,
        tables: publishedTables.map((table) => table.name).toList(),
      ),
    );
  }
  final plan = SchemaPlanner(
    package: package,
    published: published,
    file: file,
    isDropTablesAllowed: isDropTablesAllowed,
  ).plan();
  probeStatements(package: package, version: plan.history.versions.last);
  final written = writeHistory(history: plan.history, languageVersion: languageVersion);
  return PackagePlan(
    history: plan.history,
    added: plan.isChanged ? [plan.history.versions.last] : const [],
    file: written == history?.source ? null : written,
  );
}

String _droppedRefusal({
  required String file,
  required String module,
  required int version,
  required List<String> tables,
}) =>
    '$file holds the published tables of the module $module (version '
    '$version: ${tables.join(', ')}), but no @Table model is left. The '
    'builder never drops a published table on its own, since that deletes '
    'the rows of every user. To drop them on purpose, give the builder the '
    'option allow_drop_tables in build.yaml:\n'
    '\n'
    '  targets:\n'
    '    \$default:\n'
    '      builders:\n'
    '        fiber_database|tables:\n'
    '          options:\n'
    '            allow_drop_tables: true\n'
    '\n'
    'Then build: the builder records version ${version + 1}, which drops '
    'the tables, and keeps the generated library, whose open() runs it on '
    'the devices. Open the module once more in the app so that they do, and '
    'remove the option once the version is recorded. To keep the tables, '
    'put the models back.';
