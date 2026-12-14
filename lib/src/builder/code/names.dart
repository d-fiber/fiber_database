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

/// [name] in snake_case, as the columns and tables are named: `pinnedAt`
/// gives `pinned_at`, `HTTPCache` gives `http_cache`.
String snakeCase(String name) => name
    .replaceAllMapped(RegExp('([A-Z]+)([A-Z][a-z])'), (match) => '${match[1]}_${match[2]}')
    .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (match) => '${match[1]}_${match[2]}')
    .toLowerCase();

/// [name] with its first letter in lowercase: `Note` gives `note`.
String lowerFirst(String name) => name.isEmpty ? name : '${name[0].toLowerCase()}${name.substring(1)}';

/// [name] with its first letter in uppercase: `pinnedAt` gives `PinnedAt`.
String upperFirst(String name) => name.isEmpty ? name : '${name[0].toUpperCase()}${name.substring(1)}';

/// The plural of the English noun [name] in lowerCamelCase, as the getter
/// of a table is named: `note` gives `notes`, `category` gives
/// `categories`, `box` gives `boxes`.
String pluralOf(String name) {
  final lower = name.toLowerCase();
  if (RegExp(r'[^aeiou]y$').hasMatch(lower)) {
    return '${name.substring(0, name.length - 1)}ies';
  }
  if (RegExp(r'(s|x|z|ch|sh)$').hasMatch(lower)) return '${name}es';
  return '${name}s';
}

/// [name], in snake_case, in lowerCamelCase: `book_tags` gives `bookTags`.
String camelCase(String name) {
  final parts = name.split('_').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) return name;
  return [parts.first, for (final part in parts.skip(1)) upperFirst(part)].join();
}
