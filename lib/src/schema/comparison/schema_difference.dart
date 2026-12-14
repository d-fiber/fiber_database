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

/// One difference between the last shipped version and the models: [what]
/// changed, and the [statements] that apply it, `null` when it needs a step
/// written by hand.
@immutable
final class SchemaDifference {
  /// What changed, in a sentence.
  final String what;

  /// The statements that close this difference, or `null` when only a step
  /// written by hand can.
  final List<String>? statements;

  /// A difference that [statements] close.
  const SchemaDifference({required this.what, required List<String> this.statements});

  /// A difference that only a step written by hand can close, because it
  /// could lose or misread the rows already stored.
  const SchemaDifference.note(this.what) : statements = null;

  /// Whether the builder can close this difference on its own.
  bool get isAutomatic => statements != null;

  @override
  String toString() => '- $what';

  @override
  bool operator ==(Object other) =>
      other is SchemaDifference && other.what == what && '${other.statements}' == '$statements';

  @override
  int get hashCode => Object.hash(what, '$statements');
}
