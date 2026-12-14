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

import 'package:fiber_database/fiber_database.dart';

import '../values/json_map_converter.dart';
import '../values/milliseconds_converter.dart';
import '../values/priority.dart';
import '../values/priority_list_converter.dart';

/// The hits of one priority on one day: a key of an enum and an int, in a
/// table without row id, written by key.
@Table(name: 'counters', primaryKey: ['level', 'day'], isWithoutRowId: true)
final class Counter {
  /// The priority counted.
  final Priority level;

  /// The day counted, as a number.
  final int day;

  /// How many hits.
  final int hits;

  /// The time spent, kept in milliseconds.
  @Convert(MillisecondsConverter())
  @Default.stored(0)
  @ColumnName('spent_ms')
  final Duration spent;

  /// The priorities seen with it.
  @Convert(PriorityListConverter())
  final List<Priority>? seen;

  /// Free values.
  @Convert(JsonMapConverter())
  final Map<String, Object?>? extra;

  /// A counter of [level] on [day].
  const Counter({
    required this.level,
    required this.day,
    this.hits = 0,
    this.spent = Duration.zero,
    this.seen,
    this.extra,
  });
}
