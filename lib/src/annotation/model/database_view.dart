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

/// Marks a class whose instances are the rows of a view: a saved `SELECT`
/// read like a table.
///
/// Use it for a read several screens share, such as a count per author, so
/// the query lives in one place and returns typed rows. The class is final,
/// its fields are values (`int`, `String`, an enum...), and its unnamed
/// constructor takes each one as a named parameter. Each field reads the
/// column named after it in snake_case, or after its `@ColumnName`. A query
/// that does not compile or misses a column fails the build; a changed
/// query replaces the view in the next version.
///
/// ```dart
/// @DatabaseView(
///   name: 'book_counts',
///   query: 'SELECT author_id, count(*) AS books FROM my_app_books '
///       'GROUP BY author_id',
/// )
/// final class BookCount {
///   final int authorId;
///   final int books;
///
///   const BookCount({required this.authorId, required this.books});
/// }
///
/// final counts = db.bookCounts.all.get();
/// ```
@Target({TargetKind.classType})
final class DatabaseView {
  /// The name of the view's getter: lowercase letters, digits and
  /// underscores.
  final String name;

  /// The `SELECT` statement, naming tables by their full names such as
  /// `my_app_books`.
  final String query;

  /// The view [name] that runs [query].
  const DatabaseView({required this.name, required this.query});
}
