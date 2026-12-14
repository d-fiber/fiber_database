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

/// Turns a value of a type the tables cannot store, [D], into one they
/// can, [S], and back.
///
/// Use it with `@Convert` to store your own type, such as a point or a
/// color. [S] is `int`, `double`, `String` or `Uint8List`. Write a final
/// class with a const constructor without arguments.
///
/// ```dart
/// final class PointConverter extends ColumnConverter<Point, String> {
///   const PointConverter();
///
///   @override
///   String toSql(Point value) => '${value.x},${value.y}';
///
///   @override
///   Point fromSql(String value) {
///     final [x, y] = value.split(',');
///     return Point(int.parse(x), int.parse(y));
///   }
/// }
/// ```
abstract base class ColumnConverter<D extends Object, S extends Object> {
  /// A converter.
  const ColumnConverter();

  /// [value] as it is stored.
  S toSql(D value);

  /// The stored [value] back as a [D].
  D fromSql(S value);
}
