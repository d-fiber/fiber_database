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
import 'package:fiber_database/src/builder/write/tables_section.dart';

/// The extension of a `Ref` of a model, with its key and the row it
/// refers to.
final class RefExtensionSection extends ModelSection {
  /// The section written with [tables].
  RefExtensionSection(super.tables);

  @override
  bool includes(ModelSpec model) => tables.isReferenced(model.className);

  @override
  void write(ModelSpec model) {
    final name = model.className;
    final key = model.key.type;
    code
      ..writeln()
      ..writeln('/// The key and the row of a reference to a [$name].')
      ..writeln('extension ${name}RefExtension on db.Ref<$name> {')
      ..writeln('  /// The key of the row referred to.')
      ..writeln('  ${key.code} get ${model.key.name} => key as ${key.code};')
      ..writeln()
      ..writeln('  /// The row referred to, read from [tables], or `null` when it is deleted.')
      ..writeln(
        '  $name? get(${package.className} tables) => '
        'tables.${model.getterName}.key(${model.key.name}).get();',
      )
      ..writeln('}');
  }
}
