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

import 'package:fiber_database/src/builder/spec/view_spec.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The shape, the mapping and the typed columns of a view.
final class ViewSection extends TablesSection {
  /// The section written with [tables].
  ViewSection(super.tables);

  /// Writes the shape, the mapping and the typed columns of [view].
  void write(ViewSpec view) {
    final name = view.className;
    final where = view.whereName;
    final readTables = tables.readTables[view.query]!;
    code
      ..writeln()
      ..writeln('/// The shape of the view of [$name].')
      ..writeln('const db.ViewShape<$name, $where> ${view.shapeName} = db.ViewShape(')
      ..writeln("  name: '${view.viewIn(package.module)}',")
      ..writeln('  columns: [${view.fields.map((field) => "'${field.column}'").join(', ')}],')
      ..writeln('  read: _read$name,')
      ..writeln('  where: $where.new,')
      ..writeln('  tables: {${readTables.map((table) => "'$table'").join(', ')}},')
      ..writeln(');')
      ..writeln()
      ..writeln(
        '$name _read$name(db.RowValues row, int at, db.Loaded loaded) => '
        '$name(',
      );
    for (var index = 0; index < view.fields.length; index++) {
      final field = view.fields[index];
      code.writeln('  ${field.name}: ${field.type.readCode(index == 0 ? 'at' : 'at + $index')},');
    }
    code
      ..writeln(');')
      ..writeln()
      ..writeln(
        '/// The typed columns of the view of [$name], to write the '
        'conditions of a query.',
      )
      ..writeln('final class $where extends db.Columns<$where> with db.Where<$where> {')
      ..writeln('  /// The columns of the view called [alias] in the query.')
      ..writeln('  $where(String alias) : super(db.ColumnScope(alias));')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  $where fresh() => $where(columnScope.alias);');
    for (final field in view.fields) {
      code
        ..writeln()
        ..writeln('  /// The column of [$name.${field.name}].')
        ..writeln(
          '  ${tables.valueColumn(name: field.name, column: field.column, type: field.type).replaceAll('<R, ', '<$where, ')}',
        );
    }
    code.writeln('}');
  }
}
