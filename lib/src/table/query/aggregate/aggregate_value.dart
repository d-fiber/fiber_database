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

import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/query/aggregate/having_condition.dart';
import 'package:meta/meta.dart';

/// The aggregate of a group, on which a `having` writes its condition.
final class AggregateValue<V> {
  final Object? Function(V value) _encode;

  /// The aggregate of a group, compared after [encode] writes the value
  /// it is compared with.
  @internal
  AggregateValue(Object? Function(V value) encode) : _encode = encode;

  /// The groups whose aggregate is [value].
  HavingCondition eq(V value) => HavingCondition(comparator: ComparisonOperator.equal, value: _encode(value));

  /// The groups whose aggregate is greater than [value].
  HavingCondition gt(V value) => HavingCondition(comparator: ComparisonOperator.greater, value: _encode(value));

  /// The groups whose aggregate is greater than or equal to [value].
  HavingCondition gte(V value) => HavingCondition(comparator: ComparisonOperator.greaterOrEqual, value: _encode(value));

  /// The groups whose aggregate is less than [value].
  HavingCondition lt(V value) => HavingCondition(comparator: ComparisonOperator.less, value: _encode(value));

  /// The groups whose aggregate is less than or equal to [value].
  HavingCondition lte(V value) => HavingCondition(comparator: ComparisonOperator.lessOrEqual, value: _encode(value));
}
