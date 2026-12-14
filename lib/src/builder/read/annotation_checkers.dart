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

import 'package:source_gen/source_gen.dart';

/// The annotations of `database` the builder reads, found by name so
/// that the builder does not load the package it reads.
// ignore: avoid_classes_with_only_static_members
abstract final class Checkers {
  /// `@Table`.
  static final TypeChecker table = _named('Table');

  /// `@DatabaseView`.
  static final TypeChecker view = _named('DatabaseView');

  /// `@SqlQuery`.
  static final TypeChecker sqlQuery = _named('SqlQuery');

  /// `@MigrationStep`.
  static final TypeChecker step = _named('MigrationStep');

  /// `@Seed`.
  static final TypeChecker seed = _named('Seed');

  /// `@ColumnName`.
  static final TypeChecker columnName = _named('ColumnName');

  /// `@PrimaryKey`.
  static final TypeChecker primaryKey = _named('PrimaryKey');

  /// `@Unique`.
  static final TypeChecker unique = _named('Unique');

  /// `@Indexed`.
  static final TypeChecker indexedAnnotation = _named('Indexed');

  /// `@References`.
  static final TypeChecker references = _named('References');

  /// `@Default`.
  static final TypeChecker defaultValue = _named('Default');

  /// `@CreatedAt`.
  static final TypeChecker createdAt = _named('CreatedAt');

  /// `@UpdatedAt`.
  static final TypeChecker updatedAt = _named('UpdatedAt');

  /// `@Version`.
  static final TypeChecker version = _named('Version');

  /// `@EnumAs`.
  static final TypeChecker enumAs = _named('EnumAs');

  /// `@Convert`.
  static final TypeChecker convert = _named('Convert');

  /// `ColumnConverter`.
  static final TypeChecker converter = _named('ColumnConverter');

  /// The rules `@TextLength`, `@Range` and `@Matches`.
  static final TypeChecker rule = _named('ValueRule');

  /// `@Searchable`.
  static final TypeChecker searchable = _named('Searchable');

  /// `@RenamedFrom`.
  static final TypeChecker renamedFrom = _named('RenamedFrom');

  /// `Ref`.
  static final TypeChecker ref = _named('Ref');

  /// The annotations only a value field takes, refused on a related row, a
  /// `Ref`, a list and an embedded object.
  static final List<TypeChecker> valueOnly = [
    primaryKey,
    indexedAnnotation,
    defaultValue,
    createdAt,
    updatedAt,
    version,
    enumAs,
    convert,
    rule,
    searchable,
  ];

  static TypeChecker _named(String name) => TypeChecker.typeNamedLiterally(name, inPackage: 'fiber_database');
}
