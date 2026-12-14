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
import 'package:meta/meta.dart';

/// What the builder read of one `@DatabaseView` class.
@immutable
final class ViewSpec {
  /// The name of the class.
  final String className;

  /// The library that declares it.
  final String libraryUri;

  /// What follows the name of the module in the name of the view.
  final String viewName;

  /// The `SELECT` statement of the view.
  final String query;

  /// Its fields, each one a value read from the column of its name.
  final List<ValueField> fields;

  /// The view of [className], declared in [libraryUri].
  const ViewSpec({
    required this.className,
    required this.libraryUri,
    required this.viewName,
    required this.query,
    required this.fields,
  });

  /// The name of its view in the module [module].
  String viewIn(String module) => '${module}_$viewName';

  /// The name of its getter on the generated tables.
  String get getterName => camelCase(viewName);

  /// The name of the generated typed columns of the view.
  String get whereName => '${className}Where';

  /// The name of the generated shape of the view.
  String get shapeName => '_${lowerFirst(className)}View';
}
