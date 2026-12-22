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

import 'dart:io';
import 'dart:math';

import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// The pauses between two tries of a write that waits for a lock, spaced as
/// SQLite spaces them; the last one repeats.
const List<Duration> _lockPauses = [
  Duration(milliseconds: 1),
  Duration(milliseconds: 2),
  Duration(milliseconds: 5),
  Duration(milliseconds: 10),
  Duration(milliseconds: 15),
  Duration(milliseconds: 20),
  Duration(milliseconds: 25),
  Duration(milliseconds: 25),
  Duration(milliseconds: 25),
  Duration(milliseconds: 50),
  Duration(milliseconds: 50),
  Duration(milliseconds: 100),
];

/// Makes a write on [database] wait up to [timeout] for the lock of another
/// connection, such as a background isolate, timed on the clock.
///
/// The busy timeout of SQLite adds up the pauses it planned, not the time
/// spent: a signal that ends a pause early, as the Dart profiler of a debug
/// build sends on Linux and Android, cuts 2.5 s down to a few milliseconds.
/// `sleep` goes back to sleep after such a signal.
@internal
void waitForLocks({required CommonDatabase database, required Duration timeout}) {
  final waited = Stopwatch();
  database.busyHandler = (count) {
    if (count == 0) {
      waited
        ..reset()
        ..start();
    }
    final left = timeout - waited.elapsed;
    if (left <= Duration.zero) return false;
    final pause = _lockPauses[min(count, _lockPauses.length - 1)];
    sleep(pause < left ? pause : left);
    return true;
  };
}
