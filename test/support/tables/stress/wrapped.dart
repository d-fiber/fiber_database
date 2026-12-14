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

import '../values/bytes.dart';
import '../values/code.dart';
import '../values/flag.dart';
import '../values/level.dart';
import '../values/ratio.dart';
import '../values/span.dart';
import '../values/stamp.dart';
import '../values/wrapped_id.dart';

/// A row whose every value is an extension type, over each kind a column
/// holds.
@Table()
final class Wrapped {
  /// The key SQLite gave it.
  final WrappedId id;

  /// A date.
  final Stamp stamp;

  /// A priority.
  final Level level;

  /// A duration or null.
  final Span? span;

  /// Bytes or null.
  final Bytes? bytes;

  /// A bool or null.
  final Flag? flag;

  /// A double or null.
  final Ratio? ratio;

  /// A code or null.
  final Code? code;

  /// A row with [stamp] and [level], the others missing.
  const Wrapped({
    required this.id,
    required this.stamp,
    required this.level,
    this.span,
    this.bytes,
    this.flag,
    this.ratio,
    this.code,
  });
}
