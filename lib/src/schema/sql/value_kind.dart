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

import 'package:fiber_database/src/schema/sql/sql_type.dart';

/// What the Dart value of a column is, which decides how it is written to
/// its [SqlType] and read back.
///
/// Two kinds may share a type: a `DateTime` and an `int` are both an
/// `INTEGER`, but a column that changes from one to the other reads its
/// rows in another way, so the comparison of two schemas compares kinds.
enum ValueKind {
  /// An `int`, kept as it is.
  integer(SqlType.integer),

  /// A `double`, kept as it is.
  real(SqlType.real),

  /// A `bool`, kept as 0 or 1.
  boolean(SqlType.integer),

  /// A `String`, kept as it is.
  text(SqlType.text),

  /// A `DateTime`, kept as microseconds since the epoch in UTC.
  dateTime(SqlType.integer),

  /// A `Duration`, kept as microseconds.
  duration(SqlType.integer),

  /// A `Uint8List`, kept as bytes.
  blob(SqlType.blob),

  /// An enum, kept as the name of its value.
  enumeration(SqlType.text),

  /// An enum marked `@EnumAs.index()`, kept as the index of its value.
  enumIndex(SqlType.integer);

  /// The type of the column that holds a value of this kind.
  final SqlType sqlType;

  const ValueKind(this.sqlType);

  /// Whether the values of this kind have an order, so that a column of
  /// this kind takes `gt`, `lt` and `between`.
  bool get isOrdered => switch (this) {
    integer || real || text || dateTime || duration => true,
    boolean || blob || enumeration || enumIndex => false,
  };
}
