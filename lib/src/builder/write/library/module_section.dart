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

import 'package:fiber_database/src/builder/code/dart_string.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';
import 'package:fiber_database/src/schema/version/schema_step.dart';
import 'package:fiber_database/src/schema/version/schema_version.dart';

/// The module of the tables: its name, and its migrations replayed from
/// the history, each one with its seeds, which run after the last missing
/// step so that they write the tables of the last version.
final class ModuleSection extends LibrarySection {
  /// The section written with [tables].
  ModuleSection(super.tables);

  @override
  void write() {
    code
      ..writeln()
      ..writeln('/// The name and the migrations of the module.')
      ..writeln('final class ${package.moduleClassName} extends db.DatabaseModule {')
      ..writeln('  const ${package.moduleClassName}();')
      ..writeln()
      ..writeln('  @override')
      ..writeln("  db.ModuleName get name => db.ModuleName('${package.module}');")
      ..writeln()
      ..writeln('  @override')
      ..writeln('  List<db.DatabaseMigration> get migrations => const [');
    for (final version in tables.history.versions) {
      if (version.seeds.isEmpty) {
        _writeStep(step: version.step, indent: '    ');
        continue;
      }
      code.writeln('    db.DatabaseMigration.seeded(');
      code.write('      step: ');
      _writeStep(step: version.step, indent: '      ', isInline: true);
      code
        ..writeln('      seeds: _seedsOf${version.version},')
        ..writeln('    ),');
    }
    code
      ..writeln('  ];')
      ..writeln('}');
    for (final version in tables.history.versions) {
      if (version.seeds.isNotEmpty) {
        _writeSeeds(version);
      }
    }
  }

  /// Writes [step] as an item of a list of migrations, at [indent], its
  /// first line [isInline] after what the line already holds.
  void _writeStep({required SchemaStep step, required String indent, bool isInline = false}) {
    final start = isInline ? '' : indent;
    switch (step) {
      case SqlSchemaStep(:final statements):
        code.writeln('${start}db.DatabaseMigration.sql([');
        for (final statement in statements) {
          code.writeln('$indent  ${dartString(statement)},');
        }
        code.writeln('$indent]),');
      case CodeSchemaStep(:final method):
        code.writeln('${start}db.DatabaseMigration.code($method),');
    }
  }

  void _writeSeeds(SchemaVersion version) {
    code
      ..writeln()
      ..writeln(
        '/// The seeds of version ${version.version}, inserted once the last '
        'missing step ran.',
      )
      ..writeln('void _seedsOf${version.version}(sql.CommonDatabase database) {');
    for (final name in version.seeds) {
      final seed = package.seeds.firstWhere((seed) => seed.name == name);
      final target = tables.model(seed.target);
      code.writeln('  db.seedRows(database: database, shape: ${target.shapeName}, drafts: $name());');
    }
    code.writeln('}');
  }
}
