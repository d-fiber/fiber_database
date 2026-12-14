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

import 'genre.dart';
import 'price.dart';
import 'price_converter.dart';
import 'writer.dart';

/// A novel of a writer, searched by title, never twice the same title for
/// one writer.
@Table(
  unique: [
    Index(['writer', 'title']),
  ],
  indexes: [
    Index(['writer', 'pages']),
  ],
)
final class Novel {
  /// The key SQLite gave it.
  final int id;

  /// The title of the novel.
  @Searchable()
  final String title;

  /// Who wrote it.
  final Writer writer;

  /// How many pages it has.
  final int pages;

  /// Its genre, kept by index.
  @EnumAs.index()
  final Genre genre;

  /// Its price, when it has one.
  @Convert(PriceConverter())
  final Price? price;

  /// Its ISBN, digits and dashes, never twice.
  @Unique()
  @Matches('[0-9-]{10,17}')
  final String? isbn;

  /// The novel [title] by [writer].
  const Novel({
    required this.id,
    required this.title,
    required this.writer,
    this.pages = 100,
    this.genre = Genre.novel,
    this.price,
    this.isbn,
  });
}
