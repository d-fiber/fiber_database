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
import 'package:fiber_database/src/builder/spec/query/queries_spec.dart';
import 'package:fiber_database/src/builder/spec/query/query_answer.dart';
import 'package:fiber_database/src/builder/spec/query/query_method_spec.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The implementation of a class of `@SqlQuery` statements.
final class QueriesSection extends TablesSection {
  /// The section written with [tables].
  QueriesSection(super.tables);

  /// Writes the implementation of [queries].
  void write(QueriesSpec queries) {
    final name = queries.implementationName;
    code
      ..writeln()
      ..writeln(
        '/// The statements of [${queries.className}], run on the tables of '
        'the package.',
      )
      ..writeln('final class $name implements ${queries.className} {')
      ..writeln('  $name(this._tables);')
      ..writeln()
      ..writeln('  final ${package.className} _tables;');
    queries.methods.forEach(_writeQueryMethod);
    code.writeln('}');
  }

  void _writeQueryMethod(QueryMethodSpec method) {
    final positional = [
      for (final parameter in method.parameters)
        if (!parameter.isNamed) '${parameter.type.declaration} ${parameter.name}',
    ];
    final named = [
      for (final parameter in method.parameters)
        if (parameter.isNamed) 'required ${parameter.type.declaration} ${parameter.name}',
    ];
    final signature = [...positional, if (named.isNotEmpty) '{${named.join(', ')}}'].join(', ');
    final row = method.rowClass ?? method.rowType!.declaration;
    final returns = switch (method.answer) {
      QueryAnswer.list => 'List<$row>',
      QueryAnswer.first => '$row?',
      QueryAnswer.stream => 'Stream<List<$row>>',
    };
    final types = {for (final parameter in method.parameters) parameter.name: parameter.type};
    final arguments = method.order.map((name) => types[name]!.writeCode(name)).toList();
    final read = StringBuffer()
      ..writeln(
        '    final rows = db.RawRows.select(owner: _tables, sql: ${dartString(method.sql)}, '
        'arguments: [${arguments.join(', ')}]);',
      );
    final String build;
    if (method.rowType case final type?) {
      build = type.readCode('0');
    } else {
      for (var index = 0; index < method.rowFields.length; index++) {
        read.writeln("    final c$index = rows.indexOf('${method.rowFields[index].column}');");
      }
      build =
          '${method.rowClass}(${[for (var index = 0; index < method.rowFields.length; index++) '${method.rowFields[index].name}: ${method.rowFields[index].type.readCode('c$index')}'].join(', ')})';
    }
    final list = '[for (final row in rows.rows) $build]';
    code
      ..writeln()
      ..writeln('  @override')
      ..writeln('  $returns ${method.name}($signature) {');
    switch (method.answer) {
      case QueryAnswer.list:
        code
          ..write(read)
          ..writeln('    return $list;');
      case QueryAnswer.first:
        code
          ..write(read)
          ..writeln('    return $list.firstOrNull;');
      case QueryAnswer.stream:
        code
          ..writeln(
            '    return db.RawRows.stream(owner: _tables, tables: {${tables.readTables[method.sql]!.map((table) => "'$table'").join(', ')}}, read: () {',
          )
          ..write(read)
          ..writeln('    return $list;')
          ..writeln('    });');
    }
    code.writeln('  }');
  }
}
