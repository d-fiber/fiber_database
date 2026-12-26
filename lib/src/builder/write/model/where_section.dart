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

import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/relation/relation_index.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The typed columns of the table of a model, on which a query writes its
/// conditions, with the columns of its reverse relations.
final class WhereSection extends ModelSection {
  /// The section written with [tables].
  WhereSection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.whereName;
    code
      ..writeln()
      ..writeln(
        '/// The typed columns of the table of [${model.className}], to '
        'write the conditions of a query.',
      )
      ..writeln(
        'final class $name extends ${model.columnsName}<$name> '
        'with db.Where<$name> {',
      )
      ..writeln('  /// The columns of the table called [alias] in the query.')
      ..writeln('  $name(String alias) : super(db.ColumnScope(alias));')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  $name fresh() => $name(columnScope.alias);');
    for (final reverse in reversesOf(package: package, target: model)) {
      final source = reverse.source;
      code
        ..writeln()
        ..writeln(
          '  /// The rows of [${source.className}] whose '
          '[${source.className}.${reverse.field.name}] is this row.',
        )
        ..writeln(
          '  late final db.ReverseColumn<$name, ${source.whereName}, '
          '${source.className}> ${reverse.name} = db.ReverseColumn(scope: columnScope, '
          'reverse: ${reverse.shapeNameOf(model)}, create: ${source.whereName}.new);',
        );
    }
    code.writeln('}');
  }
}
