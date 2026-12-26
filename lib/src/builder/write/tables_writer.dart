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

import 'package:fiber_database/src/builder/check/package_check.dart';
import 'package:fiber_database/src/builder/history/history_file.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/builder/write/generated_format.dart';
import 'package:fiber_database/src/builder/write/library/header_section.dart';
import 'package:fiber_database/src/builder/write/library/module_section.dart';
import 'package:fiber_database/src/builder/write/library/tables_class_section.dart';
import 'package:fiber_database/src/builder/write/model/columns_section.dart';
import 'package:fiber_database/src/builder/write/model/draft_section.dart';
import 'package:fiber_database/src/builder/write/model/equality_section.dart';
import 'package:fiber_database/src/builder/write/model/key_class_section.dart';
import 'package:fiber_database/src/builder/write/model/mapping_section.dart';
import 'package:fiber_database/src/builder/write/model/model_extension_section.dart';
import 'package:fiber_database/src/builder/write/model/nullable_columns_section.dart';
import 'package:fiber_database/src/builder/write/model/ref_extension_section.dart';
import 'package:fiber_database/src/builder/write/model/shape_section.dart';
import 'package:fiber_database/src/builder/write/model/table_extension_section.dart';
import 'package:fiber_database/src/builder/write/model/updates_section.dart';
import 'package:fiber_database/src/builder/write/model/where_section.dart';
import 'package:fiber_database/src/builder/write/queries_section.dart';
import 'package:fiber_database/src/builder/write/tables_code.dart';
import 'package:fiber_database/src/builder/write/tables_section.dart';
import 'package:fiber_database/src/builder/write/view_section.dart';
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:pub_semver/pub_semver.dart';

/// The generated library of the tables of [package], whose versions are
/// [history]: the class of its tables with its module, and for each model
/// the shape of its table, its typed columns, its typed updates, its draft,
/// the extensions of its table and of its model, and its equality; for
/// each embedded class its typed columns; for each view its shape and its
/// typed columns; and for each class of statements its implementation.
///
/// The library is formatted as `dart format` formats it in a package whose
/// language version is [languageVersion]. Its documentation names
/// [historyFile], the history file of the tables, relative to the package.
String writeTables({
  required PackageSpec package,
  required ModuleHistory history,
  required Version languageVersion,
  String historyFile = historyPath,
}) {
  final tables = TablesCode(package: package, history: history, historyFile: historyFile);
  final columns = ColumnsSection(tables);
  final equality = EqualitySection(tables);
  final library = <LibrarySection>[HeaderSection(tables), TablesClassSection(tables), ModuleSection(tables)];
  final models = <ModelSection>[
    ShapeSection(tables),
    MappingSection(tables),
    columns,
    NullableColumnsSection(tables, columns: columns),
    WhereSection(tables),
    UpdatesSection(tables),
    DraftSection(tables),
    KeyClassSection(tables),
    TableExtensionSection(tables),
    ModelExtensionSection(tables),
    equality,
    RefExtensionSection(tables),
  ];
  for (final section in library) {
    section.write();
  }
  for (final model in package.models) {
    for (final section in models) {
      if (section.includes(model)) {
        section.write(model);
      }
    }
  }
  final embedded = <String, EmbeddedField>{for (final field in embeddedFieldsOf(package)) field.className: field};
  for (final field in embedded.values) {
    columns.writeEmbedded(field: field);
  }
  for (final field in tables.optionalEmbedded.values) {
    columns.writeEmbedded(field: field, isOptional: true);
  }
  embedded.values.forEach(equality.writeEmbedded);
  package.views.forEach(ViewSection(tables).write);
  package.queries.forEach(QueriesSection(tables).write);
  return formatGenerated(code: '${tables.code}', languageVersion: languageVersion);
}
