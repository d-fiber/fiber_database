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

import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Database database;
  late StatementCache statements;

  setUp(() {
    database = sqlite3.openInMemory()..execute('CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)');
    statements = StatementCache(() => database);
  });

  tearDown(() {
    statements.close();
    database.close();
  });

  test('a kept statement is prepared once and run again', () {
    // Arrange
    const sql = 'INSERT INTO items (name) VALUES (?)';
    final first = statements.kept(sql)..execute(['a']);

    // Act
    final second = statements.kept(sql)..execute(['b']);

    // Assert
    expect(second, same(first));
    expect(database.select('SELECT name FROM items').length, 2);
  });

  test('a recent statement is freed once more recent ones fill the cache', () {
    // Arrange
    final first = statements.recent('SELECT 0');

    // Act
    for (var index = 1; index <= StatementCache.recentCapacity; index++) {
      statements.recent('SELECT $index');
    }

    // Assert
    expect(first.select, throwsStateError);
    expect(statements.recent('SELECT 0'), isNot(same(first)));
  });

  test('a recent statement used again is kept the longest', () {
    // Arrange
    final first = statements.recent('SELECT 0');
    statements.recent('SELECT 1');

    // Act
    statements.recent('SELECT 0');
    for (var index = 2; index <= StatementCache.recentCapacity; index++) {
      statements.recent('SELECT $index');
    }

    // Assert
    expect(statements.recent('SELECT 0'), same(first));
  });

  test('close frees every statement', () {
    // Arrange
    final kept = statements.kept('SELECT 1');
    final recent = statements.recent('SELECT 2');

    // Act
    statements.close();

    // Assert
    expect(kept.select, throwsStateError);
    expect(recent.select, throwsStateError);
    expect(statements.kept('SELECT 1').select().single.values, [1]);
  });

  test('the statements of another database are freed, never reused', () {
    // Arrange
    final other = sqlite3.openInMemory();
    addTearDown(other.close);
    var current = database;
    final cache = StatementCache(() => current);
    addTearDown(cache.close);
    final first = cache.kept('SELECT 1');

    // Act
    current = other;
    final second = cache.kept('SELECT 1');

    // Assert
    expect(second, isNot(same(first)));
    expect(first.select, throwsStateError);
    expect(second.select().single.values, [1]);
  });
}
