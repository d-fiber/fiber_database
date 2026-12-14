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

import 'package:fiber_database/src/table/transfer/transfer_problem.dart';
import 'package:fiber_database/src/table/write/result/violation.dart';

/// What an import returns: [Transferred] with the number of rows written,
/// or [TransferRejected] with why nothing was kept.
sealed class TransferResult {
  const TransferResult();
}

/// An import that wrote [rows] rows.
final class Transferred extends TransferResult {
  /// How many rows it wrote.
  final int rows;

  /// The import of [rows] rows.
  const Transferred(this.rows);
}

/// An import refused for [problem], as [detail] says; nothing of it was
/// kept.
final class TransferRejected extends TransferResult {
  /// Why it was refused.
  final TransferProblem problem;

  /// What was refused, in a sentence.
  final String detail;

  /// The table of the row refused, for [TransferProblem.invalid].
  final String? table;

  /// The index of the row refused among the rows of its table in the
  /// backup, from 0, for [TransferProblem.invalid].
  final int? row;

  /// The field and the rule it breaks, for [TransferProblem.invalid].
  final Violation? violation;

  /// The import refused for [problem], and for [TransferProblem.invalid]
  /// the [row] of [table] and the [violation] that refused it.
  const TransferRejected({required this.problem, required this.detail, this.table, this.row, this.violation});

  @override
  String toString() => 'TransferRejected(${problem.name}: $detail)';
}
