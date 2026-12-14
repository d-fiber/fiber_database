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

import 'package:meta/meta_meta.dart';

/// Marks an abstract method whose body is the SQL statement [sql].
///
/// Use it for a read the typed queries cannot express, such as a `WITH`
/// statement or a window function. Write the method in an abstract
/// interface class and the builder writes its body. Parameters are bound by
/// name: `:min` takes the parameter `min`. The method returns a `List` of
/// values or of a final class whose fields match the columns by name, a
/// single `T?` for the first row, or a `Stream` of a list that gives the
/// rows now, then again when one of the tables it reads changes. A
/// statement that does not compile, or misses a parameter or a column,
/// fails the build.
///
/// ```dart
/// abstract interface class BookQueries {
///   @SqlQuery('SELECT title FROM my_app_books WHERE pages > :min')
///   List<String> longTitles(int min);
///
///   @SqlQuery('SELECT title FROM my_app_books ORDER BY title')
///   Stream<List<String>> titles();
/// }
/// ```
@Target({TargetKind.method})
final class SqlQuery {
  /// The statement, a `SELECT` or a `WITH`.
  final String sql;

  /// Runs [sql] as the body of the method.
  const SqlQuery(this.sql);
}
