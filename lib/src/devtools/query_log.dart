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

import 'dart:collection';

import 'package:fiber_database/src/devtools/logged_query.dart';
import 'package:flutter/foundation.dart';

/// The log of the statements of the app.
@internal
final QueryLog queryLog = QueryLog._();

/// The last statements the typed tables ran, with their timings, kept in
/// debug mode once DevTools turns it on.
@internal
final class QueryLog {
  QueryLog._();

  /// How many statements are kept, the oldest dropped first.
  static const int capacity = 200;
  final ListQueue<LoggedQuery> _entries = ListQueue();

  /// Whether the statements are timed and kept, turned on by DevTools.
  bool isEnabled = false;

  /// The statements kept, the oldest first.
  List<LoggedQuery> get entries => List.unmodifiable(_entries);

  /// Forgets the statements kept.
  void clear() => _entries.clear();

  /// Runs [run], the statement [sql], timing it when the log is on.
  R timed<R>({required String sql, required R Function() run}) {
    if (!kDebugMode || !isEnabled) return run();
    final stopwatch = Stopwatch()..start();
    try {
      return run();
    } finally {
      _entries.add(LoggedQuery(sql: sql, micros: stopwatch.elapsedMicroseconds, at: DateTime.now()));
      while (_entries.length > capacity) {
        _entries.removeFirst();
      }
    }
  }
}
