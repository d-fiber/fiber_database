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

import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/builder/spec/query/query_answer.dart';
import 'package:fiber_database/src/builder/spec/query/query_parameter.dart';
import 'package:meta/meta.dart';

/// One `@SqlQuery` method.
@immutable
final class QueryMethodSpec {
  /// The name of the method.
  final String name;

  /// The statement, its `:name` parameters replaced by `?`.
  final String sql;

  /// The parameter bound to each `?` of [sql], by name, in order.
  final List<String> order;

  /// The parameters of the method, in their order.
  final List<QueryParameter> parameters;

  /// How it answers its rows.
  final QueryAnswer answer;

  /// The type of a row of one value, or `null` for a row class.
  final FieldType? rowType;

  /// The class of a row of several columns, or `null`.
  final String? rowClass;

  /// The library of [rowClass], or `null`.
  final String? rowLibrary;

  /// The fields of [rowClass], each one read from the column of its name.
  final List<ValueField> rowFields;

  /// The method [name] that runs [sql].
  const QueryMethodSpec({
    required this.name,
    required this.sql,
    required this.order,
    required this.parameters,
    required this.answer,
    required this.rowType,
    required this.rowClass,
    required this.rowLibrary,
    required this.rowFields,
  });
}
