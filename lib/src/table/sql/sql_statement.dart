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

import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:meta/meta.dart';

/// A statement being written: its text, and the values bound to each `?`
/// of it, in order.
///
/// Every value is bound, never written into the text, so a value that
/// looks like SQL is only ever a value.
@internal
final class SqlStatement {
  final StringBuffer _text = StringBuffer();
  final List<Object?> _parameters = [];

  /// An empty statement.
  SqlStatement();

  /// The text of the statement.
  String get text => _text.toString();

  /// The values bound to the `?` of [text], in order.
  List<Object?> get parameters => _parameters;

  /// Adds [sql] to the text.
  void write(String sql) => _text.write(sql);

  /// Adds the name [name] between double quotes.
  void writeIdentifier(String name) => _text.write(SqlIdentifier.quote(name));

  /// Adds [column], qualified by the alias of its table:
  /// `"t0"."title"`.
  void writeColumn(ColumnRef column) {
    writeIdentifier(column.alias);
    _text.write('.');
    writeIdentifier(column.name);
  }

  /// Binds [values] to the `?` written so far as plain text, in order.
  void addParameters(List<Object?> values) => _parameters.addAll(values);

  /// Adds a `?` bound to [value].
  void writeParameter(Object? value) {
    _parameters.add(value);
    _text.write('?');
  }

  /// Adds the names [names] between double quotes, separated by commas.
  void writeIdentifiers(List<String> names) {
    for (var index = 0; index < names.length; index++) {
      if (index > 0) {
        _text.write(', ');
      }
      writeIdentifier(names[index]);
    }
  }
}
