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

import 'dart:convert';

import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/comparison_operator.dart';
import 'package:fiber_database/src/table/condition/condition.dart';
import 'package:fiber_database/src/table/condition/text_position.dart';
import 'package:fiber_database/src/table/sql/sql_statement.dart';
import 'package:flutter_test/flutter_test.dart';

SqlStatement _written(Condition condition) {
  final statement = SqlStatement();
  condition.writeTo(statement);
  return statement;
}

void main() {
  test('a comparison binds its value', () {
    // Arrange
    const condition = Comparison(
      column: ColumnRef(alias: 't0', name: 'text'),
      comparator: ComparisonOperator.lessOrEqual,
      value: 'a',
    );

    // Act
    final statement = _written(condition);

    // Assert
    expect(statement.text, '"t0"."text" <= ?');
    expect(statement.parameters, ['a']);
  });

  test('a membership binds each value', () {
    // Arrange
    const condition = Membership(
      column: ColumnRef(alias: 't0', name: 'id'),
      values: [1, 2, 3],
    );

    // Act
    final statement = _written(condition);

    // Assert
    expect(statement.text, '"t0"."id" IN (?, ?, ?)');
    expect(statement.parameters, [1, 2, 3]);
  });

  test('a range and a null check', () {
    // Arrange
    const condition = Conjunction([
      Range(
        column: ColumnRef(alias: 't0', name: 'views'),
        low: 1,
        high: 9,
      ),
      NullCheck(
        column: ColumnRef(alias: 't0', name: 'pinned_at'),
        isNull: false,
      ),
    ]);

    // Act
    final statement = _written(condition);

    // Assert
    expect(statement.text, '("t0"."views" BETWEEN ? AND ? AND "t0"."pinned_at" IS NOT NULL)');
    expect(statement.parameters, [1, 9]);
  });

  test('each text match keeps its text out of the SQL', () {
    // Arrange
    const start = TextMatch(
      column: ColumnRef(alias: 't0', name: 'text'),
      text: '🧪a',
      position: TextPosition.start,
    );
    const end = TextMatch(
      column: ColumnRef(alias: 't0', name: 'text'),
      text: 'b',
      position: TextPosition.end,
    );
    const anywhere = TextMatch(
      column: ColumnRef(alias: 't0', name: 'text'),
      text: 'c',
      position: TextPosition.anywhere,
    );
    const ignoring = TextMatch(
      column: ColumnRef(alias: 't0', name: 'text'),
      text: '5%_',
      position: TextPosition.anywhereIgnoringCase,
    );

    // Act
    final statements = [
      for (final condition in [start, end, anywhere, ignoring]) _written(condition),
    ];

    // Assert
    expect(statements[0].text, 'substr(CAST("t0"."text" AS BLOB), 1, ?) = ?');
    expect(statements[0].parameters, [5, utf8.encode('🧪a')]);
    expect(statements[1].text, 'substr(CAST("t0"."text" AS BLOB), ?) = ?');
    expect(statements[1].parameters, [-1, utf8.encode('b')]);
    expect(statements[2].text, 'instr("t0"."text", ?) > 0');
    expect(statements[3].text, 'instr(lower("t0"."text"), lower(?)) > 0');
    expect(statements[3].parameters, ['5%_']);
  });

  test('a negation keeps the rows where its condition is unknown', () {
    // Arrange
    final condition =
        const Negation(
          Comparison(
            column: ColumnRef(alias: 't0', name: 'a'),
            comparator: ComparisonOperator.equal,
            value: 1,
          ),
        ) |
        const MatchesNothing();

    // Act
    final statement = _written(condition);

    // Assert
    expect(statement.text, '(("t0"."a" = ?) IS NOT TRUE OR 0)');
  });

  test('a comparison of two columns and a subquery bind nothing but the '
      'values', () {
    // Arrange
    final condition = InSubquery(
      column: const ColumnRef(alias: 't0', name: 'id'),
      select: (statement) => statement.write('"t1"."book_id" FROM "tags" AS "t1"'),
      condition: const Conjunction([
        ColumnComparison(
          column: ColumnRef(alias: 't1', name: 'tag_id'),
          comparator: ComparisonOperator.equal,
          other: ColumnRef(alias: 't2', name: 'id'),
        ),
        Comparison(
          column: ColumnRef(alias: 't2', name: 'label'),
          comparator: ComparisonOperator.equal,
          value: 'x',
        ),
      ]),
    );

    // Act
    final statement = _written(condition);

    // Assert
    expect(
      statement.text,
      '"t0"."id" IN (SELECT "t1"."book_id" FROM "tags" AS "t1" WHERE '
      '("t1"."tag_id" = "t2"."id" AND "t2"."label" = ?))',
    );
    expect(statement.parameters, ['x']);
  });
}
