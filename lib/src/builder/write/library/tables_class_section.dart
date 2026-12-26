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
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The class of the tables of the package, `<Package>Tables`: its
/// module, how it opens, and a getter per table, view and class of
/// statements.
final class TablesClassSection extends LibrarySection {
  static const String _clockDoc =
      '  /// [clock] replaces the time the tables read (`@CreatedAt`, '
      '`@UpdatedAt`, expiry, trash), in a test.';

  /// The section written with [tables].
  TablesClassSection(super.tables);

  @override
  void write() {
    final name = package.className;
    code
      ..writeln()
      ..writeln(
        '/// The tables of this package: open them once with [open], then '
        'read and write each table through its getter.',
      )
      ..writeln('final class $name extends db.ModuleDatabase {')
      ..writeln('  $name._(super.lease);')
      ..writeln()
      ..writeln(
        '  /// The module of these tables, whose versions are recorded in '
        '`${tables.historyFile}`.',
      )
      ..writeln('  static const db.DatabaseModule module = ${package.moduleClassName}();')
      ..writeln()
      ..writeln(
        '  /// Opens the tables, bringing them up to date first; [close] '
        'releases them.',
      )
      ..writeln('  ///')
      ..writeln(
        '  /// [database] and [keys] replace the file and the system key '
        'store in a test.',
      )
      ..writeln('  ///')
      ..writeln(_clockDoc)
      ..writeln('  static Future<$name> open({')
      ..writeln('    sql.CommonDatabase? database,')
      ..writeln('    db.DatabaseKeyStore keys = const db.DatabaseKeyStore.secure(),')
      ..writeln('    db.DatabaseClock clock = db.systemClock,')
      ..writeln('  }) async => $name._(')
      ..writeln(
        '    await db.Database.open(module: module, database: database, '
        'keys: keys, clock: clock),',
      )
      ..writeln('  ).._purgeExpired();')
      ..writeln()
      ..writeln('  /// Opens the tables on an empty database in memory, for a test.')
      ..writeln('  ///')
      ..writeln(_clockDoc)
      ..writeln('  static Future<$name> inMemory({db.DatabaseClock? clock}) async =>')
      ..writeln(
        '      $name._(await db.ModuleDatabase.leaseInMemory(module, '
        'clock: clock)).._purgeExpired();',
      )
      ..writeln()
      ..writeln('  @override')
      ..writeln('  List<String> get tableNames => const [');
    for (final table in tables.history.versions.last.tables) {
      code.writeln('    ${dartString(table.name)},');
    }
    code
      ..writeln('  ];')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  List<db.NodeShape<Object>> get tableShapes => const [');
    for (final model in package.models) {
      code.writeln('    ${model.shapeName},');
    }
    code
      ..writeln('  ];')
      ..writeln()
      ..writeln('  void _purgeExpired() {');
    for (final model in _expiring) {
      code.writeln('    ${model.getterName}.expired.purge();');
    }
    code.writeln('  }');
    for (final model in package.models) {
      code
        ..writeln()
        ..writeln('  /// The table of [${model.className}].')
        ..writeln(
          '  late final db.TableClient<${tables.generics(model)}> ${model.getterName} '
          '= db.TableClient(database: this, shape: ${model.shapeName});',
        );
    }
    for (final view in package.views) {
      code
        ..writeln()
        ..writeln('  /// The view of [${view.className}].')
        ..writeln(
          '  late final db.ViewClient<${view.className}, ${view.whereName}> '
          '${view.getterName} = db.ViewClient(database: this, shape: '
          '${view.shapeName});',
        );
    }
    for (final queries in package.queries) {
      code
        ..writeln()
        ..writeln('  /// The statements of [${queries.className}].')
        ..writeln(
          '  late final ${queries.className} ${queries.getterName} = '
          '${queries.implementationName}(this);',
        );
    }
    code.writeln('}');
  }

  List<ModelSpec> get _expiring => [
    for (final model in package.models)
      if (model.expiresAfter != null) model,
  ];
}
