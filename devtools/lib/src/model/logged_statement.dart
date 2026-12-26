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

import 'package:flutter/foundation.dart';

/// One statement the typed tables of the app ran, with its timing.
@immutable
final class LoggedStatement {
  /// The text of the statement.
  final String sql;

  /// How long it ran, in microseconds.
  final int micros;

  /// When it ended.
  final DateTime at;

  /// The statement [sql], which ran for [micros] microseconds at [at].
  const LoggedStatement({required this.sql, required this.micros, required this.at});

  /// The statement read from [json].
  factory LoggedStatement.fromJson(Map<String, Object?> json) => LoggedStatement(
    sql: json['sql']! as String,
    micros: json['micros']! as int,
    at: DateTime.parse(json['at']! as String),
  );

  /// Every statement of [json], the answer of `ext.database.queries`,
  /// the newest first.
  static List<LoggedStatement> listOf(Map<String, Object?> json) => (json['queries']! as List<Object?>)
      .map((entry) => LoggedStatement.fromJson(entry! as Map<String, Object?>))
      .toList();
}
