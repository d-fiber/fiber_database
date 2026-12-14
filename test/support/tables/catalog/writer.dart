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

/// A writer, searched by name, with the times and the version the table
/// keeps.
@Table()
final class Writer {
  /// The key SQLite gave it.
  final int id;

  /// The name of the writer, 1 to 40 characters.
  @Searchable()
  @TextLength(min: 1, max: 40)
  final String name;

  /// The stars of the writer, from 0 to 5.
  @Default.value(0)
  @Range(min: 0, max: 5)
  final int stars;

  /// When it was inserted.
  @CreatedAt()
  final DateTime createdAt;

  /// When it was written last.
  @UpdatedAt()
  final DateTime updatedAt;

  /// How many times it was written.
  @Version()
  final int version;

  /// Its homepage, when it has one.
  @Convert(UriConverter())
  final Uri? homepage;

  /// The writer [name].
  const Writer({
    required this.id,
    required this.name,
    required this.stars,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.homepage,
  });
}
