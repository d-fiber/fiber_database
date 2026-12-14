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

import 'package:fiber_database/fiber_database.dart';

import 'author.dart';
import 'book_id.dart';
import 'tag.dart';

/// A book, with its author, a coauthor or none, and its tags in order.
@Table()
final class Book {
  /// The key SQLite gave it.
  final BookId id;

  /// The title of the book.
  final String title;

  /// Who wrote it.
  final Author author;

  /// Who wrote it with the author, when someone did.
  final Author? coauthor;

  /// Its tags, in the order they were given.
  final List<Tag> tags;

  /// Its ISBN, when it has one, never twice.
  @Unique()
  final String? isbn;

  /// How many pages it has.
  final int pages;

  /// When it was published, when known.
  final DateTime? publishedAt;

  /// The book [title] by [author].
  const Book({
    required this.id,
    required this.title,
    required this.author,
    this.coauthor,
    this.tags = const [],
    this.isbn,
    this.pages = 0,
    this.publishedAt,
  });
}
