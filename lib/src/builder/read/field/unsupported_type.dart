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

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:fiber_database/src/builder/read/field/value_type_reader.dart';

/// The reason a field of [type] in [className] is refused, with the types
/// a field may have and the ways to keep any other one.
String unsupportedTypeReason({required String className, required DartType type}) {
  final typeName = type.getDisplayString();
  final what = switch (type.element) {
    final ExtensionTypeElement wrapper =>
      '$typeName, an extension type over '
          '${wrapper.representation.type.getDisplayString()}',
    _ => typeName,
  };
  return 'has the type $what, which the tables cannot keep. A @Table '
      'field is a value (${ValueTypeReader.allowedTypes}), another @Table '
      'model (a related row, kept as its key), a Ref of a @Table model (a '
      'key loaded on demand), a List of another @Table model (kept in a '
      'table of its own), or a final class of such values (embedded in the '
      'columns of the table). Keep a map, a set or a list of values in a '
      '@Table model of its own, whose rows hold a $className, keep another '
      'type with @Convert and a ColumnConverter, or keep it as text you '
      'encode yourself in a String field';
}
