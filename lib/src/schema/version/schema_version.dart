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
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:fiber_database/src/schema/table/view_schema.dart';
import 'package:fiber_database/src/schema/version/schema_step.dart';
import 'package:meta/meta.dart';

/// The tables of a module at one published version, and the step that
/// reached it from the version before.
@immutable
final class SchemaVersion {
  /// The version, from 1.
  final int version;

  /// How this version was reached from the one before.
  final SchemaStep step;

  /// The tables of the module at this version.
  final List<TableSchema> tables;

  /// The views of the module at this version.
  final List<ViewSchema> views;

  /// The `@Seed` functions whose rows the migration to this version
  /// inserts, in order.
  final List<String> seeds;

  /// The tables [tables] and the views [views] at [version], reached by
  /// [step], after which the seed functions [seeds] insert their rows.
  const SchemaVersion({
    required this.version,
    required this.step,
    required this.tables,
    this.views = const [],
    this.seeds = const [],
  });

  @override
  bool operator ==(Object other) =>
      other is SchemaVersion &&
      other.version == version &&
      other.step == step &&
      const ListEquality<TableSchema>().equals(other.tables, tables) &&
      const ListEquality<ViewSchema>().equals(other.views, views) &&
      const ListEquality<String>().equals(other.seeds, seeds);

  @override
  int get hashCode => Object.hash(version, step, Object.hashAll(tables), Object.hashAll(views), Object.hashAll(seeds));
}
