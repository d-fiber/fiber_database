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

import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/table/shape/node_shape.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:meta/meta.dart';

/// Writes the rows of the lists of a table: for each item, the key of its
/// owner, the key of the item and its position.
@internal
final class LinkWriter {
  /// The statements the lists are written with.
  final StatementCache statements;

  /// The lists of the table, in order.
  final List<ListShape<Object>> lists;
  late final List<String> _inserts = [for (final list in lists) _insert(list)];
  late final List<String> _deletes = [for (final list in lists) _delete(list)];

  /// A writer of [lists] through the statements of [statements].
  LinkWriter({required this.statements, required this.lists});

  static String _insert(ListShape<Object> list) =>
      'INSERT INTO ${SqlIdentifier.quote(list.table)} '
      '(${SqlIdentifier.quote(list.owner)}, ${SqlIdentifier.quote(list.item)}, '
      '${SqlIdentifier.quote(ListShape.position)}) VALUES (?, ?, ?)';

  static String _delete(ListShape<Object> list) =>
      'DELETE FROM ${SqlIdentifier.quote(list.table)} '
      'WHERE ${SqlIdentifier.quote(list.owner)} = ?';

  /// Writes the lists of the owner whose key is [owner]: for each list, in
  /// order, the keys of its items in [items]. When [isReplacing], the items the
  /// lists held before are removed first.
  void write({required Object owner, required List<List<Object>> items, required bool isReplacing}) {
    for (var index = 0; index < lists.length; index++) {
      if (isReplacing) {
        statements.kept(_deletes[index]).execute([owner]);
      }
      final insert = statements.kept(_inserts[index]);
      final keys = items[index];
      for (var position = 0; position < keys.length; position++) {
        insert.execute([owner, keys[position], position]);
      }
    }
  }
}
