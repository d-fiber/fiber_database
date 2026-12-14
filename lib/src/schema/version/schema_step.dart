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
import 'package:meta/meta.dart';

/// How one version of a module was reached from the one before: the
/// statements the builder wrote, or a step written by hand.
///
/// A shipped step never changes.
@immutable
sealed class SchemaStep {
  const SchemaStep();
}

/// A step the builder wrote: the statements that create the new tables,
/// columns and indexes.
final class SqlSchemaStep extends SchemaStep {
  /// The statements of this step, each one a single statement.
  final List<String> statements;

  /// The step that runs [statements] in order.
  const SqlSchemaStep(this.statements);

  @override
  bool operator ==(Object other) =>
      other is SqlSchemaStep && const ListEquality<String>().equals(other.statements, statements);

  @override
  int get hashCode => Object.hashAll(statements);
}

/// A step written by hand, the static method [method] of the module
/// annotated with `@MigrationStep`.
final class CodeSchemaStep extends SchemaStep {
  /// The name of the static method of the module that runs this step.
  final String method;

  /// The step that runs the method [method] of the module.
  const CodeSchemaStep(this.method);

  @override
  bool operator ==(Object other) => other is CodeSchemaStep && other.method == method;

  @override
  int get hashCode => method.hashCode;
}
