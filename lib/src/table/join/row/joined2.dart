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

/// One row of a join of two tables: the model of each, [second] being
/// null for a `leftJoin` that found no row.
///
/// ```dart
/// final rows = db.books
///     .join(
///       other: db.people,
///       on: (first, second) =>
///           first.editorId.eqColumn(second.id),
///     )
///     .get();
/// for (final Joined2(:first, :second) in rows) {
///   print('${first.title} edited by ${second.name}');
/// }
/// ```
@immutable
final class Joined2<A, B> {
  /// The model of the first table.
  final A first;

  /// The model of the second table.
  final B second;

  /// The row holding [first] and [second].
  const Joined2({required this.first, required this.second});

  @override
  bool operator ==(Object other) => other is Joined2<A, B> && other.first == first && other.second == second;

  @override
  int get hashCode => Object.hash(first, second);
}
