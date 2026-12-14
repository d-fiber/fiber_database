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

import 'package:fiber_database/src/builder/columns/table_columns.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:source_gen/source_gen.dart';

/// The names the generated tables already declare, which no table getter
/// can take.
const Set<String> reservedGetters = {
  'close',
  'database',
  'exportJson',
  'importJson',
  'inMemory',
  'tableNames',
  'hashCode',
  'lease',
  'module',
  'noSuchMethod',
  'open',
  'runtimeType',
  'toString',
  'transaction',
};

/// Checks that the models of [package] give a generated library that
/// compiles and tables that SQLite creates: every name it declares or
/// imports stands for one thing, and every table and index of the database
/// has a name of its own.
///
/// Throws an [InvalidGenerationSourceError] that names both owners of a
/// name taken twice, and what to rename.
void checkPackage(PackageSpec package) {
  _checkDeclarations(package);
  _checkTypes(package);
  _checkSqlNames(package);
}

/// The embedded fields of the models of [package], deep ones included.
Iterable<EmbeddedField> embeddedFieldsOf(PackageSpec package) sync* {
  Iterable<EmbeddedField> walk(List<FieldSpec> fields) sync* {
    for (final field in fields) {
      if (field is EmbeddedField) {
        yield field;
        yield* walk(field.fields);
      }
    }
  }

  for (final model in package.models) {
    yield* walk(model.fields);
  }
}

void _checkDeclarations(PackageSpec package) {
  final names = <String, String>{};
  void claim({required String name, required String what}) {
    final other = names[name];
    if (other != null && other != what) {
      throw InvalidGenerationSourceError(
        'The generated tables name $name twice: $other, and $what: rename the '
        'class whose name it takes.',
      );
    }
    names[name] = what;
  }

  claim(name: package.className, what: 'the tables of the package');
  for (final step in package.steps.values) {
    claim(name: step.name, what: 'the step ${step.name}');
  }
  for (final embedded in embeddedFieldsOf(package)) {
    claim(name: embedded.className, what: 'the embedded class ${embedded.className}');
    claim(name: '${embedded.className}Columns', what: 'the typed columns of ${embedded.className}');
    claim(name: 'Nullable${embedded.className}Columns', what: 'the typed columns of ${embedded.className}');
  }
  final getters = <String, String>{};
  for (final model in package.models) {
    claim(name: model.className, what: 'the model ${model.className}');
    claim(name: model.columnsName, what: 'the typed columns of ${model.className}');
    claim(name: model.nullableColumnsName, what: 'the typed columns of ${model.className}');
    claim(name: model.whereName, what: 'the typed columns of ${model.className}');
    claim(name: model.updatesName, what: 'the typed updates of ${model.className}');
    if (model.isDraftUsed) {
      claim(name: model.draftName, what: 'the draft of ${model.className}');
    }
    if (model.isKeyComposite) {
      claim(name: model.keyClassName, what: 'the key of ${model.className}');
    }
    claim(name: model.tableExtensionName, what: 'the extension of ${model.className}');
    claim(name: model.modelExtensionName, what: 'the copy of ${model.className}');
    claim(name: model.equalityName, what: 'the equality of ${model.className}');
    claim(name: '${model.className}RefExtension', what: 'the Ref of ${model.className}');
    final getter = model.getterName;
    if (reservedGetters.contains(getter)) {
      throw InvalidGenerationSourceError(
        'The table of ${model.className} would be ${package.className}.'
        '$getter, a name the generated tables already take: give it another '
        "name with @Table(name: '...').",
      );
    }
    final other = getters[getter];
    if (other != null) {
      throw InvalidGenerationSourceError(
        'The tables of $other and ${model.className} would both be '
        '${package.className}.$getter: give one of them another name with '
        "@Table(name: '...').",
      );
    }
    getters[getter] = model.className;
  }
  for (final view in package.views) {
    claim(name: view.className, what: 'the view ${view.className}');
    claim(name: view.whereName, what: 'the typed columns of ${view.className}');
    _claimGetter(package: package, getters: getters, getter: view.getterName, owner: view.className);
  }
  for (final queries in package.queries) {
    claim(name: queries.className, what: 'the statements ${queries.className}');
    _claimGetter(package: package, getters: getters, getter: queries.getterName, owner: queries.className);
  }
}

void _claimGetter({
  required PackageSpec package,
  required Map<String, String> getters,
  required String getter,
  required String owner,
}) {
  final other = getters[getter];
  if (reservedGetters.contains(getter) || other != null) {
    throw InvalidGenerationSourceError(
      '$owner would be ${package.className}.$getter, a name '
      '${other == null ? 'the generated tables already take' : 'the table of $other takes'}: '
      'rename it.',
    );
  }
  getters[getter] = owner;
}

void _checkTypes(PackageSpec package) {
  final libraries = <String, String>{};
  void claim({required String name, required String library}) {
    final other = libraries[name];
    if (other != null && other != library) {
      throw InvalidGenerationSourceError(
        'The tables of the package name two types $name, from $other and '
        'from $library, which the generated library cannot import together: '
        'rename one of them.',
      );
    }
    libraries[name] = library;
  }

  void claimFields(List<FieldSpec> fields) {
    for (final field in fields) {
      switch (field) {
        case ValueField(:final type) when type.libraries.isNotEmpty:
          claim(name: type.code, library: type.libraries.first);
          if (type.representation != null && type.kind == ValueKind.enumeration) {
            claim(name: type.enumCode ?? type.code, library: type.libraries.last);
          }
        case EmbeddedField():
          claim(name: field.className, library: field.libraryUri);
          claimFields(field.fields);
        case ValueField():
        case KeyHolderField():
        case ListField():
          break;
      }
    }
  }

  for (final model in package.models) {
    claim(name: model.className, library: model.libraryUri);
    claimFields(model.fields);
  }
  for (final view in package.views) {
    claim(name: view.className, library: view.libraryUri);
    claimFields(view.fields);
  }
  for (final queries in package.queries) {
    claim(name: queries.className, library: queries.libraryUri);
    for (final method in queries.methods) {
      if (method.rowClass case final row?) {
        claim(name: row, library: method.rowLibrary!);
        claimFields(method.rowFields);
      }
    }
  }
  for (final seed in package.seeds) {
    claim(name: seed.name, library: seed.libraryUri);
  }
  for (final step in package.steps.values) {
    claim(name: step.name, library: step.libraryUri);
  }
}

void _checkSqlNames(PackageSpec package) {
  final owners = <String, String>{};
  void claim({required String name, required String what}) {
    final other = owners[name];
    if (other != null) {
      throw InvalidGenerationSourceError(
        'The database would have two objects named $name: $other, and '
        "$what. Give one of the tables another name with @Table(name: '...'), "
        "or one of the columns another name with @ColumnName('...').",
      );
    }
    owners[name] = what;
  }

  for (final view in package.views) {
    claim(name: view.viewIn(package.module), what: 'the view ${view.className}');
  }
  for (final table in TableColumns(package).tables) {
    claim(name: table.name, what: 'the table ${table.name}');
    if (table.searchColumns.isNotEmpty) {
      claim(name: table.searchTable, what: 'the search of ${table.name}');
    }
    for (final index in table.indexes) {
      claim(
        name: index.name,
        what:
            'the ${index.isUnique ? 'unique ' : ''}index of '
            '${table.name}.${index.columns.join(', ')}',
      );
    }
  }
}
