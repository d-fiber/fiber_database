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

import 'package:flutter_test/flutter_test.dart';

import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

String _queries(String statement) =>
    '''
import 'package:fiber_database/fiber_database.dart';

abstract interface class NoteQueries {
  @SqlQuery('$statement')
  List<int> ids();
}
''';

String _view(String query) =>
    '''
import 'package:fiber_database/fiber_database.dart';

@DatabaseView(name: 'counts', query: '$query')
final class Count {
  const Count({required this.total});

  final int total;
}
''';

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  final model = simpleModel(className: 'Note', fields: ['final String text;']);

  Future<String?> refusalOf({required String scenario, required String file, required String source}) async =>
      (await fixture.build(scenario: scenario, files: {'note.dart': model, file: source})).error;

  group('a @SqlQuery', () {
    for (final MapEntry(key: name, value: statement) in {
      'a WITH that deletes':
          'WITH old AS (SELECT id FROM notes_notes) '
          'DELETE FROM notes_notes WHERE id IN (SELECT id FROM old) '
          'RETURNING id',
      'a WITH that updates':
          'WITH one AS (SELECT 1) UPDATE notes_notes '
          'SET text = text RETURNING id',
      'a WITH that inserts':
          'WITH one AS (SELECT 1 AS x) INSERT INTO '
          'notes_notes (text) SELECT x FROM one RETURNING id',
    }.entries) {
      test('$name is refused, a statement that writes', () async {
        // Arrange
        final source = _queries(statement);

        // Act
        final error = await refusalOf(scenario: 'query_${name.split(' ').last}', file: 'queries.dart', source: source);

        // Assert
        expect(error, contains('NoteQueries.ids writes to the database'));
      });
    }

    test('two statements are refused, the second one never running', () async {
      // Arrange
      final source = _queries('SELECT id FROM notes_notes; DELETE FROM notes_notes');

      // Act
      final error = await refusalOf(scenario: 'query_two', file: 'queries.dart', source: source);

      // Assert
      expect(error, contains('NoteQueries.ids holds more than one statement'));
    });

    test('a colon inside a comment is no parameter', () async {
      // Arrange
      final source = _queries('SELECT id /* :ghost, -- :other */ FROM notes_notes');

      // Act
      final outcome = await fixture.build(
        scenario: 'query_comment',
        files: {'note.dart': model, 'queries.dart': source},
      );

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    });

    test('a WITH that reads is kept', () async {
      // Arrange
      final source = _queries('WITH kept AS (SELECT id FROM notes_notes) SELECT id FROM kept');

      // Act
      final outcome = await fixture.build(scenario: 'query_with', files: {'note.dart': model, 'queries.dart': source});

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
    });
  });

  group('a view', () {
    test('a query of two statements is refused, as a migration would run '
        'both', () async {
      // Arrange
      final source = _view('SELECT count(*) AS total FROM notes_notes; DROP TABLE notes_notes');

      // Act
      final error = await refusalOf(scenario: 'view_two', file: 'view.dart', source: source);

      // Assert
      expect(error, contains('The query of the view Count holds more than one statement'));
    });

    test('a query ending with a semicolon is kept', () async {
      // Arrange
      final source = _view('SELECT count(*) AS total FROM notes_notes;');

      // Act
      final outcome = await fixture.build(scenario: 'view_semicolon', files: {'note.dart': model, 'view.dart': source});

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
    });
  });
}
