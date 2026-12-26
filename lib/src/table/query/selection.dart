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

/// Entries of a root, chosen by a selector: nothing runs until one of its
/// operations is called.
///
/// A selector such as `all`, `key(id)` or `where(...)` only says which
/// entries; [get], [stream], [count], [exists] and [delete] run the query.
/// A selection can be kept in a variable and used again:
///
/// ```dart
/// final theme = preferences.key('theme');
/// theme.get();             // the entry now, or null
/// theme.stream().listen(render);
/// theme.delete();
/// ```
///
/// Code that only reads takes a [Selection], a `ListSelection` or a
/// `KeySelection`, and works with every selector of every root.
abstract base class Selection<T extends Object, R> {
  /// A selection, for the classes that extend it.
  const Selection();

  /// The selected entries now.
  R get();

  /// The selected entries now, then again after each write that changes
  /// them.
  Stream<R> stream();

  /// How many entries are selected.
  int count();

  /// Whether at least one entry is selected.
  bool exists();

  /// Deletes the selected entries.
  void delete();
}
