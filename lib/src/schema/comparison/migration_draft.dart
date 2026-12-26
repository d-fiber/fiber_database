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

import 'package:fiber_database/src/schema/comparison/schema_difference.dart';
import 'package:meta/meta.dart';

/// The differences between two versions, split into the [statements] the
/// builder writes and the [notes] it cannot close on its own.
@immutable
final class MigrationDraft {
  /// The statements of the differences the builder closes, in order.
  final List<String> statements;

  /// The differences only a step written by hand can close.
  final List<String> notes;

  /// Every difference, in a sentence, those that need no statement
  /// included, such as a default the inserts never read.
  final List<String> changes;

  /// The draft of [differences].
  factory MigrationDraft.of(List<SchemaDifference> differences) => MigrationDraft._(
    statements: [for (final difference in differences) ...?difference.statements],
    notes: [
      for (final difference in differences)
        if (!difference.isAutomatic) difference.what,
    ],
    changes: differences.map((difference) => difference.what).toList(),
  );

  const MigrationDraft._({required this.statements, required this.notes, required this.changes});

  /// Whether the two versions are the same.
  bool get isEmpty => changes.isEmpty;

  /// Whether every difference can be closed by the builder.
  bool get isAutomatic => notes.isEmpty;
}
