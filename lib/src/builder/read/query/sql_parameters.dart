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

/// A statement whose named parameters, `:name`, are replaced by `?`, and
/// the name bound to each `?`, in order.
///
/// The texts between quotes, `'...'` and `"..."`, and the comments are
/// left as they are, so that a colon inside them is no parameter.
@immutable
final class SqlParameters {
  static final RegExp _start = RegExp('[A-Za-z_]');
  static final RegExp _part = RegExp('[A-Za-z0-9_]');

  /// The statement, each parameter a `?`.
  final String sql;

  /// The name bound to each `?` of [sql], in order, a name used twice
  /// listed twice.
  final List<String> names;

  const SqlParameters._({required this.sql, required this.names});

  /// The parameters of [statement].
  factory SqlParameters.of(String statement) {
    final sql = StringBuffer();
    final names = <String>[];
    var index = 0;
    while (index < statement.length) {
      final char = statement[index];
      if (char == "'" || char == '"') {
        final end = statement.indexOf(char, index + 1);
        final stop = end < 0 ? statement.length : end + 1;
        sql.write(statement.substring(index, stop));
        index = stop;
        continue;
      }
      if (statement.startsWith('--', index)) {
        final end = statement.indexOf('\n', index);
        final stop = end < 0 ? statement.length : end;
        sql.write(statement.substring(index, stop));
        index = stop;
        continue;
      }
      if (statement.startsWith('/*', index)) {
        final end = statement.indexOf('*/', index + 2);
        final stop = end < 0 ? statement.length : end + 2;
        sql.write(statement.substring(index, stop));
        index = stop;
        continue;
      }
      if (char == ':' && index + 1 < statement.length && _start.hasMatch(statement[index + 1])) {
        var end = index + 1;
        while (end < statement.length && _part.hasMatch(statement[end])) {
          end++;
        }
        names.add(statement.substring(index + 1, end));
        sql.write('?');
        index = end;
        continue;
      }
      sql.write(char);
      index++;
    }
    return SqlParameters._(sql: '$sql', names: List.unmodifiable(names));
  }
}
