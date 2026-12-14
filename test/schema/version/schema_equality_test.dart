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

import 'package:fiber_database/schema_history.dart';
import 'package:flutter_test/flutter_test.dart';

const ColumnSchema _id = ColumnSchema(name: 'id', kind: ValueKind.integer, isRequired: true, isPrimary: true);
const ColumnSchema _text = ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: true);
const TableSchema _notes = TableSchema(name: 'notes', columns: [_id, _text]);

void main() {
  group('ColumnSchema', () {
    test('equals a column with the same name, kind and flags, with the same hash', () {
      // Arrange
      const copy = ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: true);

      // Act
      final isEqual = copy == _text;

      // Assert
      expect(isEqual, isTrue);
      expect(copy.hashCode, _text.hashCode);
    });

    test('differs from a column that takes null', () {
      // Arrange
      const nullable = ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: false);

      // Act
      final isEqual = nullable == _text;

      // Assert
      expect(isEqual, isFalse);
    });
  });

  group('TableSchema', () {
    test('equals a table with the same columns, with the same hash', () {
      // Arrange
      const copy = TableSchema(name: 'notes', columns: [_id, _text]);

      // Act
      final isEqual = copy == _notes;

      // Assert
      expect(isEqual, isTrue);
      expect(copy.hashCode, _notes.hashCode);
    });

    test('differs from a table without row id', () {
      // Arrange
      const withoutRowId = TableSchema(name: 'notes', columns: [_id, _text], isWithoutRowId: true);

      // Act
      final isEqual = withoutRowId == _notes;

      // Assert
      expect(isEqual, isFalse);
    });
  });

  group('SchemaVersion', () {
    test('equals a version with the same step and tables, with the same hash', () {
      // Arrange
      const first = SchemaVersion(version: 1, step: SqlSchemaStep(['CREATE TABLE notes']), tables: [_notes]);
      const copy = SchemaVersion(version: 1, step: SqlSchemaStep(['CREATE TABLE notes']), tables: [_notes]);

      // Act
      final isEqual = copy == first;

      // Assert
      expect(isEqual, isTrue);
      expect(copy.hashCode, first.hashCode);
    });

    test('differs from the next version', () {
      // Arrange
      const first = SchemaVersion(version: 1, step: SqlSchemaStep(['CREATE TABLE notes']), tables: [_notes]);
      const second = SchemaVersion(version: 2, step: SqlSchemaStep(['CREATE TABLE notes']), tables: [_notes]);

      // Act
      final isEqual = second == first;

      // Assert
      expect(isEqual, isFalse);
    });
  });
}
