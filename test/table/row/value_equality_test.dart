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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bytes', () {
    test('two buffers with the same bytes are equal, with the same hash', () {
      // Arrange
      final a = Uint8List.fromList([1, 2, 3]);
      final b = Uint8List.fromList([1, 2, 3]);

      // Act
      final isEqual = ValueEquality.bytes(a: a, b: b);

      // Assert
      expect(isEqual, isTrue);
      expect(ValueEquality.hashBytes(a), ValueEquality.hashBytes(b));
    });

    test('a different byte, a different length or a null differs', () {
      // Arrange
      final a = Uint8List.fromList([1, 2, 3]);

      // Act
      final isOtherByteEqual = ValueEquality.bytes(a: a, b: Uint8List.fromList([1, 2, 4]));
      final isShorterEqual = ValueEquality.bytes(a: a, b: Uint8List.fromList([1, 2]));
      final isNullEqual = ValueEquality.bytes(a: a, b: null);

      // Assert
      expect(isOtherByteEqual, isFalse);
      expect(isShorterEqual, isFalse);
      expect(isNullEqual, isFalse);
      expect(ValueEquality.bytes(a: null, b: null), isTrue);
      expect(ValueEquality.hashBytes(null), null.hashCode);
    });
  });

  group('lists', () {
    test('two lists with equal items in the same order are equal', () {
      // Act
      final isEqual = ValueEquality.lists(a: const ['a', 'b'], b: ['a', 'b']);

      // Assert
      expect(isEqual, isTrue);
    });

    test('another order or another length differs', () {
      // Act
      final isReorderedEqual = ValueEquality.lists(a: const ['a', 'b'], b: const ['b', 'a']);
      final isShorterEqual = ValueEquality.lists(a: const ['a', 'b'], b: const ['a']);

      // Assert
      expect(isReorderedEqual, isFalse);
      expect(isShorterEqual, isFalse);
    });
  });
}
