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

import 'package:meta/meta.dart';

/// The quoting of the names of tables, columns and indexes.
@internal
final SqlIdentifier sqlIdentifier = SqlIdentifier._();

/// The names of tables, columns and indexes, as SQL writes them.
///
/// Names are quoted so a column named `order` or `group`, words of SQL,
/// stays a name.
final class SqlIdentifier {
  final RegExp _pattern = RegExp(r'^[a-z_][a-z0-9_]*$');

  /// How many quoted names [quote] remembers before it starts over.
  static const int _rememberedAtMost = 4096;
  final Map<String, String> _quoted = {};

  SqlIdentifier._();

  /// Whether [name] is lowercase letters, digits and underscores, not
  /// starting with a digit.
  bool isValid(String name) => _pattern.hasMatch(name);

  /// [name] between double quotes.
  ///
  /// Throws a [FormatException] when [name] is not [isValid], so that no
  /// text that is not a name ever reaches the SQL.
  ///
  /// A query writes the same few names again and again, so the quoted
  /// names are remembered rather than checked each time.
  String quote(String name) {
    final known = _quoted[name];
    if (known != null) return known;
    if (!isValid(name)) {
      throw FormatException('"$name" is not a lowercase SQL name.');
    }
    if (_quoted.length >= _rememberedAtMost) {
      _quoted.clear();
    }
    return _quoted[name] = '"$name"';
  }
}
