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
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/builder/write/tables_code.dart';

/// A part of the generated library of the tables, written to the code of
/// [tables].
///
/// The library is written section by section, each one in a class of its
/// own, so that the code of one kind of declaration, such as the typed
/// updates of a model, reads in one file.
abstract base class TablesSection {
  /// The library being written.
  final TablesCode tables;

  /// The section written to [tables].
  TablesSection(this.tables);

  /// The code written so far.
  StringBuffer get code => tables.code;

  /// What the builder read of the models of the package.
  PackageSpec get package => tables.package;
}

/// A part of the library written once: its header, the class of its
/// tables, or its module.
abstract base class LibrarySection extends TablesSection {
  /// The section written to [tables].
  LibrarySection(super.tables);

  /// Writes this section.
  void write();
}

/// A part of the library written for each model that [includes] it.
abstract base class ModelSection extends TablesSection {
  /// The section written to [tables].
  ModelSection(super.tables);

  /// Whether [model] has this section, every model by default.
  bool includes(ModelSpec model) => true;

  /// Writes this section for [model].
  void write(ModelSpec model);
}
