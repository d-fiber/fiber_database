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

import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// The columns a typed update sets and the columns it adds to, in order,
/// which decide the text of its statement: two updates of the same
/// columns run the same statement with other values.
@internal
@immutable
final class UpdateColumns {
  /// The columns set to a value, in order.
  final List<String> assigned;

  /// The columns added to, in order.
  final List<String> added;

  /// Keeps a hash small enough to need no allocation.
  static const int _mask = 0x3fffffff;

  const UpdateColumns._({required this.assigned, required this.added});

  /// The columns [updates] sets and adds to.
  static UpdateColumns of<U extends Updates<U>>(U updates) =>
      UpdateColumns._(assigned: List.unmodifiable(updates.assigned), added: List.unmodifiable(updates.added));

  /// Whether [updates] sets and adds to these columns, in this order.
  bool matches<U extends Updates<U>>(U updates) =>
      _same(columns: assigned, names: updates.assigned) && _same(columns: added, names: updates.added);

  static bool _same({required List<String> columns, required List<String> names}) {
    if (columns.length != names.length) return false;
    for (var index = 0; index < names.length; index++) {
      final column = columns[index];
      final name = names[index];
      if (!identical(column, name) && column != name) return false;
    }
    return true;
  }

  /// A hash of the columns [updates] sets and adds to, equal for two
  /// updates of the same columns.
  static int hashOf<U extends Updates<U>>(U updates) {
    var hash = updates.assigned.length;
    for (final name in updates.assigned) {
      hash = (hash * 31 + name.hashCode) & _mask;
    }
    for (final name in updates.added) {
      hash = (hash * 37 + name.hashCode) & _mask;
    }
    return hash;
  }
}
