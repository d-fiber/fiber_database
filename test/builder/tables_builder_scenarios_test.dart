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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/builder/sources.dart';
import '../support/builder/tables_fixture.dart';

void main() {
  late TablesFixture fixture;

  setUpAll(() async => fixture = await TablesFixture.create());
  tearDownAll(() => fixture.dispose());

  Map<String, String> notes({required String scenario, required List<String> fields, String members = ''}) => {
    'note.dart': simpleModel(className: 'Note', fields: fields),
    'steps.dart': stepsFile(members),
  };

  group('the history', () {
    test('a first build records version 1 and compiles', () async {
      // Arrange
      final files = notes(scenario: 'first', fields: ['final String text;']);

      // Act
      final outcome = await fixture.build(scenario: 'first', files: files);

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(outcome.recorded, ['v1']);
      expect(fixture.historyText('first'), contains('CREATE TABLE "notes_notes"'));
    });

    test('a build of the same models records nothing', () async {
      // Arrange
      final files = notes(scenario: 'same', fields: ['final String text;']);
      await fixture.build(scenario: 'same', files: files);

      // Act
      final outcome = await fixture.build(scenario: 'same', files: files);

      // Assert
      expect(outcome.recorded, isEmpty);
      expect('SchemaVersion('.allMatches(fixture.historyText('same')), hasLength(1));
    });

    test('an added nullable column records the next version', () async {
      // Arrange
      await fixture.build(
        scenario: 'added',
        files: notes(scenario: 'added', fields: ['final String text;']),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'added',
        files: notes(scenario: 'added', fields: ['final String text;', 'final DateTime? pinnedAt;']),
      );

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(outcome.recorded, ['v2']);
      expect(outcome.code, contains('ALTER TABLE "notes_notes" ADD COLUMN "pinned_at" INTEGER'));
      final history = fixture.historyText('added');
      expect(history.substring(0, history.indexOf('version: 2,')), isNot(contains('pinned_at')));
    });

    test('an added table records the next version', () async {
      // Arrange
      await fixture.build(
        scenario: 'table',
        files: notes(scenario: 'table', fields: ['final String text;']),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'table',
        files: {
          'tag.dart': simpleModel(className: 'Tag', fields: ['@Unique()\n  final String name;']),
        },
      );

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(outcome.recorded, ['v2']);
      expect(outcome.code, contains('CREATE UNIQUE INDEX'));
    });

    test('a removed column stops the build with the step to write', () async {
      // Arrange
      await fixture.build(
        scenario: 'removed',
        files: notes(scenario: 'removed', fields: ['final String text;', 'final int views;']),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'removed',
        files: notes(scenario: 'removed', fields: ['final String text;']),
      );

      // Assert
      expect(outcome.recorded, isEmpty);
      expect(
        outcome.error,
        allOf(
          contains(
            'The tables of notes changed since version 1 '
            '(lib/removed/database.schema.g.dart)',
          ),
          contains('- the column views of notes_notes was removed or renamed'),
          contains('@MigrationStep(2)'),
          contains('void migrateTo2(CommonDatabase database)'),
          contains('records it as version 2 in lib/removed/database.schema.g.dart'),
        ),
      );
    });

    test('a type change and a column made required are refused', () async {
      // Arrange
      await fixture.build(
        scenario: 'changed',
        files: notes(scenario: 'changed', fields: ['final String text;', 'final int? views;']),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'changed',
        files: notes(scenario: 'changed', fields: ['final int text;', 'final int views;']),
      );

      // Assert
      expect(
        outcome.error,
        allOf(
          contains('text of notes_notes changes from TEXT (text) to INTEGER'),
          contains('views of notes_notes becomes required'),
        ),
      );
    });

    test('a step written by hand is recorded in place of the change', () async {
      // Arrange
      await fixture.build(
        scenario: 'manual',
        files: notes(scenario: 'manual', fields: ['final String body;']),
      );
      const step = '''
@MigrationStep(2)
void renameBody(CommonDatabase database) =>
    database.execute('ALTER TABLE notes_notes RENAME COLUMN body TO text');
''';

      // Act
      final outcome = await fixture.build(
        scenario: 'manual',
        files: notes(scenario: 'manual', fields: ['final String text;'], members: step),
      );

      // Assert
      expect(outcome.error, isNull, reason: '$outcome');
      expect(outcome.compileErrors, isEmpty, reason: '$outcome');
      expect(outcome.recorded, ['v2']);
      expect(outcome.code, contains('db.DatabaseMigration.code(renameBody)'));
      expect(fixture.historyText('manual'), contains("step: CodeSchemaStep('renameBody')"));
    });

    test('a recorded step written by hand cannot be removed', () async {
      // Arrange
      const step = '''
@MigrationStep(2)
void touch(CommonDatabase database) {}
''';
      await fixture.build(
        scenario: 'kept',
        files: notes(scenario: 'kept', fields: ['final String text;']),
      );
      await fixture.build(
        scenario: 'kept',
        files: notes(scenario: 'kept', fields: ['final String text;'], members: step),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'kept',
        files: notes(scenario: 'kept', fields: ['final String text;']),
      );

      // Assert
      expect(
        outcome.error,
        contains(
          'Version 2 of notes runs touch, recorded in '
          'lib/kept/database.schema.g.dart, which is no @MigrationStep(2) of '
          'the package anymore',
        ),
      );
    });

    test('a step written by hand for a recorded version is refused', () async {
      // Arrange
      await fixture.build(
        scenario: 'late',
        files: notes(scenario: 'late', fields: ['final String text;']),
      );
      await fixture.build(
        scenario: 'late',
        files: notes(scenario: 'late', fields: ['final String text;', 'final int? views;']),
      );
      const step = '''
@MigrationStep(2)
void fix(CommonDatabase database) {}
''';

      // Act
      final outcome = await fixture.build(
        scenario: 'late',
        files: notes(scenario: 'late', fields: ['final String text;', 'final int? views;'], members: step),
      );

      // Assert
      expect(outcome.error, contains('give it the version 3'));
    });

    test('a step written by hand too far ahead is refused', () async {
      // Arrange
      const step = '''
@MigrationStep(5)
void fix(CommonDatabase database) {}
''';
      await fixture.build(
        scenario: 'ahead',
        files: notes(scenario: 'ahead', fields: ['final String text;']),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'ahead',
        files: notes(scenario: 'ahead', fields: ['final String text;'], members: step),
      );

      // Assert
      expect(outcome.error, contains('its next step is version 2'));
    });

    test('a step for version 1 or with the wrong signature is refused', () async {
      // Arrange
      const first = '''
@MigrationStep(1)
void create(CommonDatabase database) {}
''';
      const wrong = '''
@MigrationStep(2)
int counted(CommonDatabase database) => 0;
''';

      // Act
      final one = await fixture.build(
        scenario: 'step_one',
        files: notes(scenario: 'step_one', fields: ['final String text;'], members: first),
      );
      final signature = await fixture.build(
        scenario: 'step_signature',
        files: notes(scenario: 'step_signature', fields: ['final String text;'], members: wrong),
      );

      // Assert
      expect(one.error, contains('starts at version 2'));
      expect(signature.error, contains('write `void counted(CommonDatabase database)`'));
    });

    test('a gap in the history is refused', () async {
      // Arrange
      await fixture.build(
        scenario: 'gap',
        files: notes(scenario: 'gap', fields: ['final String text;']),
      );
      await fixture.build(
        scenario: 'gap',
        files: notes(scenario: 'gap', fields: ['final String text;', 'final int? a;']),
      );
      fixture.editHistory(scenario: 'gap', text: fixture.historyText('gap').replaceFirst('version: 2,', 'version: 5,'));

      // Act
      final outcome = await fixture.build(
        scenario: 'gap',
        files: notes(scenario: 'gap', fields: ['final String text;', 'final int? a;']),
      );

      // Assert
      expect(outcome.error, contains('skips version 2'));
    });

    test('a history of another module is refused', () async {
      // Arrange
      await fixture.build(
        scenario: 'renamed',
        files: notes(scenario: 'renamed', fields: ['final String text;']),
      );
      fixture.editHistory(
        scenario: 'renamed',
        text: fixture.historyText('renamed').replaceFirst("module: 'notes'", "module: 'other'"),
      );

      // Act
      final outcome = await fixture.build(
        scenario: 'renamed',
        files: notes(scenario: 'renamed', fields: ['final String text;']),
      );

      // Assert
      expect(
        outcome.error,
        allOf(
          contains('holds the versions of the module other, not of notes'),
          contains('Give the builder the module name other in build.yaml'),
        ),
      );
    });

    test('the history outlives the generated tables', () async {
      // Arrange
      await fixture.build(
        scenario: 'clean',
        files: notes(scenario: 'clean', fields: ['final String text;']),
      );
      await fixture.build(
        scenario: 'clean',
        files: notes(scenario: 'clean', fields: ['final String text;', 'final int? a;']),
      );
      final before = fixture.historyText('clean');
      File('${fixture.root}/lib/clean/database.tables.g.dart').deleteSync();

      // Act
      final outcome = await fixture.build(
        scenario: 'clean',
        files: notes(scenario: 'clean', fields: ['final String text;', 'final int? a;']),
      );

      // Assert
      expect(outcome.recorded, isEmpty);
      expect(fixture.historyText('clean'), before);
      expect(outcome.code, contains('ADD COLUMN "a" INTEGER'));
    });
  });
}
