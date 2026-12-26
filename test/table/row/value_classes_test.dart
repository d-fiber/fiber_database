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
import 'package:fiber_database/schema_history.dart';
import 'package:fiber_database/src/devtools/database_inspector.dart';
import 'package:fiber_database/src/schema/comparison/schema_difference.dart';
import 'package:fiber_database/src/schema/table/index_schema.dart';
import 'package:fiber_database/src/table/condition/column_ref.dart';
import 'package:fiber_database/src/table/condition/condition.dart' as condition;
import 'package:fiber_database/src/table/condition/text_position.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

/// Expects [same] to equal [value] with the same hash, and [other] to
/// differ from it.
void _expectValue({required Object value, required Object same, required Object other}) {
  expect(same, value);
  expect(same.hashCode, value.hashCode);
  expect(other, isNot(value));
}

void main() {
  test('the rows of a join, a select and a group compare by their values', () {
    // Assert
    _expectValue(
      value: const Joined2(first: 1, second: 'a'),
      same: const Joined2(first: 1, second: 'a'),
      other: const Joined2(first: 2, second: 'a'),
    );
    _expectValue(
      value: const Joined3(first: 1, second: 'a', third: true),
      same: const Joined3(first: 1, second: 'a', third: true),
      other: const Joined3(first: 1, second: 'a', third: false),
    );
    _expectValue(
      value: const Counted(value: 'a', count: 2),
      same: const Counted(value: 'a', count: 2),
      other: const Counted(value: 'a', count: 3),
    );
    _expectValue(
      value: const Selected2(first: 1, second: 'a'),
      same: const Selected2(first: 1, second: 'a'),
      other: const Selected2(first: 1, second: 'b'),
    );
    _expectValue(
      value: const Selected3(first: 1, second: 'a', third: 2.5),
      same: const Selected3(first: 1, second: 'a', third: 2.5),
      other: const Selected3(first: 1, second: 'a', third: 3.5),
    );
    _expectValue(
      value: const Group(key: 'a', value: 1),
      same: const Group(key: 'a', value: 1),
      other: const Group(key: 'b', value: 1),
    );
  });

  test('the rows of a join, a select and a group name their values', () {
    // Assert
    expect('${const Selected2(first: 1, second: 'a')}', 'Selected2(1, a)');
    expect('${const Selected3(first: 1, second: 'a', third: 2.5)}', 'Selected3(1, a, 2.5)');
    expect('${const Group(key: 'a', value: 1)}', 'Group(a, 1)');
  });

  test('a ref compares by its key and names its type', () {
    // Assert
    _expectValue(value: const Ref<String>(1), same: const Ref<String>(1), other: const Ref<String>(2));
    expect('${const Ref<String>(1)}', 'Ref<String>(1)');
  });

  test('a row with its included items compares them in order', () {
    // Assert
    _expectValue(
      value: const Included(value: 'a', items: [1, 2]),
      same: Included(value: 'a', items: List.of(const [1, 2])),
      other: const Included(value: 'a', items: [2, 1]),
    );
  });

  test('a violation compares by its field and rule and reads as a sentence', () {
    // Arrange
    const violation = Violation(field: FieldName('title'), rule: TextLength(min: 1));

    // Assert
    _expectValue(
      value: violation,
      same: const Violation(field: FieldName('title'), rule: TextLength(min: 1)),
      other: const Violation(field: FieldName('body'), rule: TextLength(min: 1)),
    );
    expect('$violation', startsWith('title must be '));
  });

  test('a page request compares by its size and cursor', () {
    // Assert
    _expectValue(
      value: const TablePageRequest(size: 10),
      same: const TablePageRequest(size: 10),
      other: const TablePageRequest(size: 20),
    );
  });

  test('a recovery compares by its reason, files and time and describes them', () {
    // Arrange
    final at = DateTime.utc(2026, 1, 2);
    DatabaseRecovery recoveryOf({
      DatabaseRecoveryReason reason = DatabaseRecoveryReason.keyLost,
      String path = 'app.sqlite',
    }) => DatabaseRecovery(reason: reason, path: path, quarantined: 'app.sqlite.old', at: at);

    // Assert
    _expectValue(
      value: recoveryOf(),
      same: recoveryOf(),
      other: recoveryOf(reason: DatabaseRecoveryReason.unreadable),
    );
    expect(recoveryOf(), isNot(recoveryOf(path: 'other.sqlite')));
    expect('${recoveryOf()}', contains('keyLost: the unreadable file app.sqlite was moved to app.sqlite.old'));
  });

  test('a module history compares by its module and versions', () {
    // Assert
    _expectValue(
      value: const ModuleHistory(module: 'notes', versions: []),
      same: const ModuleHistory(module: 'notes', versions: []),
      other: const ModuleHistory(module: 'tasks', versions: []),
    );
  });

  test('a schema difference compares by its text and statements and lists its text', () {
    // Assert
    _expectValue(
      value: const SchemaDifference(what: 'adds notes', statements: ['CREATE TABLE notes']),
      same: const SchemaDifference(what: 'adds notes', statements: ['CREATE TABLE notes']),
      other: const SchemaDifference.note('adds notes'),
    );
    expect('${const SchemaDifference.note('renames notes')}', '- renames notes');
  });

  test('the rules of a column, built at run time, describe what they accept', () {
    // Arrange
    final one = int.parse('1');
    final rules = <ValueRule>[TextLength(min: one, max: 3), Range(min: one), Matches('[a-z]+$one')];

    // Act
    final descriptions = rules.map((rule) => rule.description).toList();

    // Assert
    expect(descriptions, ['from 1 to 3 characters', 'a number from 1 to any', 'a text matching [a-z]+1']);
    expect(rules.last.accepts('ab1'), isTrue);
    expect(rules.last.accepts('AB1'), isFalse);
  });

  test('a column reference compares by its alias and name', () {
    // Assert
    _expectValue(
      value: const ColumnRef(alias: 't0', name: 'id'),
      same: const ColumnRef(alias: 't0', name: 'id'),
      other: const ColumnRef(alias: 't1', name: 'id'),
    );
  });

  test('every primary key names how its key is generated', () {
    // Arrange
    final constructors = <PrimaryKey Function()>[
      PrimaryKey.new,
      PrimaryKey.autoIncrement,
      PrimaryKey.rowId,
      PrimaryKey.uuid,
      PrimaryKey.ulid,
    ];

    // Act
    final generations = constructors.map((constructor) => constructor().generation).toList();

    // Assert
    expect(generations, [
      KeyGeneration.app,
      KeyGeneration.autoIncrement,
      KeyGeneration.rowId,
      KeyGeneration.uuid,
      KeyGeneration.ulid,
    ]);
  });

  test('the setup errors of a build without encryption or search say what to change', () {
    // Act
    final notEncrypted = DatabaseNotEncryptedError();
    final searchUnavailable = DatabaseSearchUnavailableError('notes');

    // Assert
    expect(notEncrypted.name, 'DatabaseNotEncryptedError');
    expect(searchUnavailable.message, contains('The table notes searches its rows with FTS5'));
  });

  test('a foreign key compares by its table, column and delete rule', () {
    // Assert
    _expectValue(
      value: const ForeignKey(table: 'folders', column: 'id'),
      same: const ForeignKey(table: 'folders', column: 'id'),
      other: const ForeignKey(table: 'folders', column: 'id', onDelete: OnChange.cascade),
    );
  });

  test('each condition names the aliases of the tables it reads', () {
    // Arrange
    const id = ColumnRef(alias: 't0', name: 'id');
    const title = ColumnRef(alias: 't1', name: 'title');
    const conditions = <condition.Condition>[
      condition.KeyMembership(
        columns: [id],
        keys: [
          [1],
        ],
      ),
      condition.Range(column: id, low: 1, high: 3),
      condition.TextMatch(column: title, text: 'a', position: TextPosition.anywhere),
      condition.Negation(condition.Range(column: id, low: 1, high: 3)),
      condition.MatchesNothing(),
    ];

    // Act
    final aliases = conditions.map((item) => item.aliases).toList();
    final either = const condition.Disjunction(conditions).aliases;

    // Assert
    expect(aliases, [
      {'t0'},
      {'t0'},
      {'t1'},
      {'t0'},
      <String>{},
    ]);
    expect(either, {'t0', 't1'});
  });

  test('the steps, views and indexes of a schema compare by their values', () {
    // Assert
    _expectValue(
      value: const CodeSchemaStep('moveNotes'),
      same: const CodeSchemaStep('moveNotes'),
      other: const CodeSchemaStep('moveTasks'),
    );
    _expectValue(
      value: const ViewSchema(name: 'recent', query: 'SELECT 1'),
      same: const ViewSchema(name: 'recent', query: 'SELECT 1'),
      other: const ViewSchema(name: 'recent', query: 'SELECT 2'),
    );
    _expectValue(
      value: const IndexGroup(columns: ['title']),
      same: const IndexGroup(columns: ['title']),
      other: const IndexGroup(columns: ['title'], isUnique: true),
    );
    _expectValue(
      value: const IndexSchema(table: 'notes', columns: ['title'], isUnique: false),
      same: const IndexSchema(table: 'notes', columns: ['title'], isUnique: false),
      other: const IndexSchema(table: 'notes', columns: ['title'], isUnique: true),
    );
  });

  test('the defaults and enum storages of a field keep what they were given', () {
    // Arrange
    final defaults = <Default Function(Object)>[Default.value, Default.stored];
    final storages = <EnumAs Function()>[EnumAs.name, EnumAs.index];

    // Act
    final value = defaults.first(1);
    final stored = defaults.last('1');
    final now = Default.now.call();

    // Assert
    expect(value.value, 1);
    expect(stored.stored, '1');
    expect(now.isNow, isTrue);
    expect(storages.map((storage) => storage().isByIndex).toList(), [false, true]);
  });

  test('a refused import names its problem and its detail', () {
    // Arrange
    const rejected = TransferRejected(problem: TransferProblem.version, detail: 'version 3 is newer');

    // Assert
    expect('$rejected', 'TransferRejected(version: version 3 is newer)');
  });

  test('the inspector reads a closed database as closed, and a non-finite number as text', () {
    // Arrange
    final database = sqlite3.openInMemory()
      ..execute('CREATE TABLE numbers (value REAL)')
      ..execute('INSERT INTO numbers VALUES (9e999)');
    addTearDown(database.close);

    // Act
    final closed = databaseInspector.rows(database: null, table: 'numbers', offset: 0, limit: 10);
    final open = databaseInspector.rows(database: database, table: 'numbers', offset: 0, limit: 10);

    // Assert
    expect(closed, {'open': false});
    expect(open['rows'], [
      ['Infinity'],
    ]);
  });
}
