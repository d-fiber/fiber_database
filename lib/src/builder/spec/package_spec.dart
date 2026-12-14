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
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/query/queries_spec.dart';
import 'package:fiber_database/src/builder/spec/seed_spec.dart';
import 'package:fiber_database/src/builder/spec/step_spec.dart';
import 'package:fiber_database/src/builder/spec/view_spec.dart';
import 'package:meta/meta.dart';

/// What the builder read of the `@Table` models of one package, which form
/// one module named after the package.
@immutable
final class PackageSpec {
  /// The name of the module, the package by default.
  final String module;

  /// The models, in the order of their libraries, then of their
  /// declaration.
  final List<ModelSpec> models;

  /// The functions annotated `@MigrationStep`, by version.
  final Map<int, StepSpec> steps;

  /// The `@DatabaseView` classes, in order.
  final List<ViewSpec> views;

  /// The classes of `@SqlQuery` methods, in order.
  final List<QueriesSpec> queries;

  /// The functions annotated `@Seed`, in order.
  final List<SeedSpec> seeds;

  /// The models [models] of the module [module].
  const PackageSpec({
    required this.module,
    required this.models,
    required this.steps,
    this.views = const [],
    this.queries = const [],
    this.seeds = const [],
  });

  /// The name of the generated class of the tables: `NotesTables` for the
  /// module `notes`.
  String get className => '${[for (final part in module.split('_')) upperFirst(part)].join()}Tables';

  /// The name of the generated module.
  String get moduleClassName => '_${className.substring(0, className.length - 'Tables'.length)}Module';

  /// The model named [className], or `null`.
  ModelSpec? model(String className) {
    for (final model in models) {
      if (model.className == className) return model;
    }
    return null;
  }
}
