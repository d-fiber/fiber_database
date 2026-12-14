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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';

import '../values/priority.dart';

/// A row whose values may each be missing, to check the three-valued logic
/// of SQL, the updates that add to a column and the cost of an index.
@Table()
final class Measure {
  /// The key SQLite gave it.
  final int id;

  /// An int or null.
  final int? count;

  /// A double or null.
  final double? ratio;

  /// A text or null.
  final String? label;

  /// A bool or null.
  final bool? flag;

  /// An enum or null.
  final Priority? level;

  /// A date or null.
  final DateTime? at;

  /// A duration or null.
  final Duration? span;

  /// Bytes or null.
  final Uint8List? data;

  /// An int that is never null.
  final int score;

  /// A double that is never null.
  final double total;

  /// An int with an index.
  @Indexed()
  final int rank;

  /// An int without an index.
  final int weight;

  /// A measure with the values given, the others missing.
  const Measure({
    required this.id,
    this.count,
    this.ratio,
    this.label,
    this.flag,
    this.level,
    this.at,
    this.span,
    this.data,
    this.score = 0,
    this.total = 0,
    this.rank = 0,
    this.weight = 0,
  });
}
