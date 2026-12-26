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

import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/relation/relation_index.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The extension of the table of a model with the queries its reverse
/// relations, its links and its search give.
final class TableExtensionSection extends ModelSection {
  /// The section written with [tables].
  TableExtensionSection(super.tables);

  @override
  void write(ModelSpec model) {
    final name = model.className;
    final reverses = reversesOf(package: package, target: model);
    final links = linksOf(package: package, near: model);
    final isSearchable = model.searchFields.isNotEmpty;
    final isReferenced = tables.isReferenced(name);
    if (reverses.isEmpty && links.isEmpty && !isSearchable && !isReferenced) return;
    final variable = lowerFirst(name);
    code
      ..writeln()
      ..writeln(
        '/// The queries the relations and the search of [$name] add to its '
        'table.',
      )
      ..writeln(
        'extension ${model.tableExtensionName} on db.TableClient<'
        '${tables.generics(model)}> {',
      );
    if (reverses.isNotEmpty || links.isNotEmpty) {
      code.writeln('  ${package.className} get _tables => owner as ${package.className};');
    }
    for (final reverse in reverses) {
      final source = reverse.source;
      final condition = switch (reverse.field) {
        RefField() => 'o.${reverse.field.name}.eq(db.Ref<$name>($variable.${model.key.name}))',
        _ => 'o.${reverse.field.name}.${model.key.name}.eq($variable.${model.key.name})',
      };
      code
        ..writeln()
        ..writeln(
          '  /// The rows of [${source.className}] whose '
          '[${source.className}.${reverse.field.name}] is [$variable].',
        )
        ..writeln(
          '  db.FilteredQuery<${source.className}, ${source.whereName}, '
          '${source.updatesName}> ${reverse.name}Of($name $variable) => '
          '_tables.${source.getterName}.where((o) => $condition);',
        );
    }
    for (final link in links) {
      final far = tables.model(link.far.target);
      final through = link.link;
      code
        ..writeln()
        ..writeln(
          '  /// The rows of [${far.className}] linked to [$variable] '
          'through [${through.className}], ordered and filtered on the links.',
        )
        ..writeln(
          '  db.Through<${far.className}, ${through.className}, '
          '${through.whereName}, ${through.updatesName}> ${link.methodName}('
          '$name $variable) => db.Through(links: _tables.${through.getterName}.where('
          ' (o) => o.${link.near.name}.${model.key.name}.eq('
          '$variable.${model.key.name})), far: (link) => link.${link.far.name});',
        );
    }
    if (isSearchable) {
      code
        ..writeln()
        ..writeln(
          '  /// The rows whose searchable fields match [text], the most '
          'relevant first.',
        )
        ..writeln(
          '  db.SearchQuery<$name, ${model.whereName}> search(String text) => '
          'searchQuery(text);',
        );
    }
    code.writeln('}');
  }
}
