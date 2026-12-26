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

import 'package:fiber_database/src/builder/module/table_modules.dart';
import 'package:fiber_database/src/builder/read/package_reader.dart';
import 'package:fiber_database/src/builder/tables_builder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/builder/sources.dart';
import '../../support/builder/tables_fixture.dart';

void main() {
  const split = <String, Object?>{
    'modules': {'jobs': 'lib/src/jobs/', 'preferences': 'lib/src/preferences'},
  };

  Matcher refusal(String text) =>
      throwsA(isA<ArgumentError>().having((e) => '${e.message}', 'message', contains(text)));

  group('a package without the option modules', () {
    test('holds one module that writes the files of the package', () {
      // Arrange
      const options = <String, Object?>{};

      // Act
      final modules = TableModules.fromOptions(options);

      // Assert
      expect(modules.isSplit, isFalse);
      expect(modules.modules, hasLength(1));
      expect(modules.modules.single.name, isNull);
      expect(modules.modules.single.folder, 'lib/');
      expect(modules.modules.single.tablesFile, 'gen/database/tables.g.dart');
      expect(modules.modules.single.historyFile, 'lib/gen/database/schema.g.dart');
    });

    test('names its module after the option module', () {
      // Arrange
      const options = <String, Object?>{'module': 'jobs'};

      // Act
      final modules = TableModules.fromOptions(options);

      // Assert
      expect(modules.modules.single.name, 'jobs');
      expect(modules.modules.single.tablesFile, 'gen/database/tables.g.dart');
    });

    test('puts every library of lib/ in its module', () {
      // Arrange
      final modules = TableModules.fromOptions(const {});

      // Act
      final module = modules.moduleOf('lib/src/deep/note.dart');

      // Assert
      expect(module, same(modules.modules.single));
    });

    test('builds the one generated library of the package', () {
      // Arrange
      final modules = TableModules.fromOptions(const {});

      // Act
      final extensions = TablesBuilder(modules: modules).buildExtensions;

      // Assert
      expect(extensions, {
        r'$lib$': ['gen/database/tables.g.dart'],
      });
    });
  });

  group('a package with the option modules', () {
    test('holds one module per entry, with files named after it', () {
      // Arrange
      const options = split;

      // Act
      final modules = TableModules.fromOptions(options);

      // Assert
      expect(modules.isSplit, isTrue);
      expect(modules.modules.map((module) => module.name).toList(), ['jobs', 'preferences']);
      expect(modules.modules.map((module) => module.folder).toList(), ['lib/src/jobs/', 'lib/src/preferences/']);
      expect(modules.modules.map((module) => module.tablesFile).toList(), [
        'gen/database/jobs.tables.g.dart',
        'gen/database/preferences.tables.g.dart',
      ]);
      expect(modules.modules.map((module) => module.historyFile).toList(), [
        'lib/gen/database/jobs.schema.g.dart',
        'lib/gen/database/preferences.schema.g.dart',
      ]);
    });

    test('builds one generated library per module', () {
      // Arrange
      final modules = TableModules.fromOptions(split);

      // Act
      final extensions = TablesBuilder(modules: modules).buildExtensions;

      // Assert
      expect(extensions, {
        r'$lib$': ['gen/database/jobs.tables.g.dart', 'gen/database/preferences.tables.g.dart'],
      });
    });

    test('puts a library in the module of its folder', () {
      // Arrange
      final modules = TableModules.fromOptions(split);

      // Act
      final jobs = modules.moduleOf('lib/src/jobs/store/job_row.dart');
      final preferences = modules.moduleOf('lib/src/preferences/database/preference_row.dart');

      // Assert
      expect(jobs?.name, 'jobs');
      expect(preferences?.name, 'preferences');
    });

    test('puts a library outside every folder in no module', () {
      // Arrange
      final modules = TableModules.fromOptions(split);

      // Act
      final outside = [
        modules.moduleOf('lib/src/other/row.dart'),
        modules.moduleOf('lib/src/jobs_extra/row.dart'),
        modules.moduleOf('lib/row.dart'),
      ];

      // Assert
      expect(outside, [null, null, null]);
    });

    test('says which folders a stray library may move to', () {
      // Arrange
      final modules = TableModules.fromOptions(split);

      // Act
      final message = modules.strayRefusal('lib/src/other/row.dart');

      // Assert
      expect(message, contains('lib/src/other/row.dart declares a @Table'));
      expect(message, contains('(jobs: lib/src/jobs/, preferences: lib/src/preferences/)'));
    });
  });

  group('the option output', () {
    for (final output in <Object>['lib/gen/', 'lib/', 'lib/gen/database/', 3]) {
      test('is refused as $output, since the folder is fixed', () {
        // Arrange
        final options = <String, Object?>{...split, 'output': output};

        // Act
        TableModules read() => TableModules.fromOptions(options);

        // Assert
        expect(
          read,
          refusal(
            'The option output of fiber_database:tables is gone: the tables '
            'and their history now always go to lib/gen/database/.',
          ),
        );
      });
    }
  });

  group('a history left by an earlier builder', () {
    test('is found in lib/ and in the former output folder', () {
      // Arrange
      final module = TableModules.fromOptions(const {}).modules.single;
      const paths = [
        'lib/database.schema.g.dart',
        'lib/database.tables.g.dart',
        'lib/gen/database.schema.g.dart',
        'lib/src/note.dart',
        'test/database.schema.g.dart',
      ];

      // Act
      final formers = module.formerHistories(paths);

      // Assert
      expect(formers, ['lib/database.schema.g.dart', 'lib/gen/database.schema.g.dart']);
    });

    test('is found under the former name of its module', () {
      // Arrange
      final modules = TableModules.fromOptions(split).modules;
      const paths = [
        'lib/database.jobs.schema.g.dart',
        'lib/gen/database.preferences.schema.g.dart',
        'lib/gen/database/jobs.schema.g.dart',
      ];

      // Act
      final formers = modules.map((module) => module.formerHistories(paths)).toList();

      // Assert
      expect(formers, [
        ['lib/database.jobs.schema.g.dart'],
        ['lib/gen/database.preferences.schema.g.dart'],
      ]);
    });

    test('is never one of lib/gen/database/', () {
      // Arrange
      final module = TableModules.fromOptions(const {}).modules.single;
      const paths = ['lib/gen/database/schema.g.dart', 'lib/gen/database/database.schema.g.dart'];

      // Act
      final formers = module.formerHistories(paths);

      // Assert
      expect(formers, isEmpty);
    });

    test('stops the build of one module with the git mv to run', () {
      // Arrange
      final module = TableModules.fromOptions(const {}).modules.single;
      const paths = ['lib/database.schema.g.dart', 'lib/database.tables.g.dart'];

      // Act
      final message = module.historyLeftBehind(package: 'notes', formers: module.formerHistories(paths), paths: paths);

      // Assert
      expect(
        message,
        startsWith(
          'The history of the tables of the module notes is still in '
          'lib/database.schema.g.dart, while fiber_database now keeps it in '
          'lib/gen/database/schema.g.dart. A build that went on would start '
          'a second history at version 1',
        ),
      );
      expect(
        message,
        endsWith(
          '  mkdir -p lib/gen/database/\n'
          '  git mv lib/database.schema.g.dart lib/gen/database/schema.g.dart\n'
          '  git mv lib/database.tables.g.dart lib/gen/database/tables.g.dart\n'
          'then import package:notes/gen/database/tables.g.dart in place of '
          'package:notes/database.tables.g.dart.',
        ),
      );
    });

    test('stops the build of a module of several with its own names', () {
      // Arrange
      final module = TableModules.fromOptions(split).modules.first;
      const paths = ['lib/gen/database.jobs.schema.g.dart', 'lib/gen/database.jobs.tables.g.dart'];

      // Act
      final message = module.historyLeftBehind(
        package: 'jobs_app',
        formers: module.formerHistories(paths),
        paths: paths,
      );

      // Assert
      expect(
        message,
        contains(
          '  git mv lib/gen/database.jobs.schema.g.dart '
          'lib/gen/database/jobs.schema.g.dart\n'
          '  git mv lib/gen/database.jobs.tables.g.dart '
          'lib/gen/database/jobs.tables.g.dart\n'
          'then import package:jobs_app/gen/database/jobs.tables.g.dart '
          'in place of package:jobs_app/gen/database.jobs.tables.g.dart.',
        ),
      );
    });

    test('moves the history alone when its tables are gone', () {
      // Arrange
      final module = TableModules.fromOptions(const {}).modules.single;
      const paths = ['lib/database.schema.g.dart'];

      // Act
      final message = module.historyLeftBehind(package: 'notes', formers: module.formerHistories(paths), paths: paths);

      // Assert
      expect(
        message,
        contains(
          'git mv lib/database.schema.g.dart lib/gen/database/schema.g.dart\n'
          'then import',
        ),
      );
    });

    test('asks which one to keep when it lies in several files', () {
      // Arrange
      final module = TableModules.fromOptions(const {}).modules.single;
      const paths = ['lib/database.schema.g.dart', 'lib/gen/database.schema.g.dart'];

      // Act
      final message = module.historyLeftBehind(package: 'notes', formers: module.formerHistories(paths), paths: paths);

      // Assert
      expect(
        message,
        contains(
          'is in several files, lib/database.schema.g.dart and '
          'lib/gen/database.schema.g.dart, and none in '
          'lib/gen/database/schema.g.dart',
        ),
      );
      expect(message, contains('git mv <that file> lib/gen/database/schema.g.dart'));
    });
  });

  group('the option modules refuses', () {
    test('the option module beside it', () {
      // Arrange
      final options = {...split, 'module': 'jobs'};

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('module and modules'));
    });

    test('a value that is not a map', () {
      // Arrange
      const options = <String, Object?>{'modules': 'lib/src/jobs/'};

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('maps the name of each module'));
    });

    test('an empty map', () {
      // Arrange
      const options = <String, Object?>{'modules': <String, String>{}};

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('maps the name of each module'));
    });

    test('a folder that is not text', () {
      // Arrange
      const options = <String, Object?>{
        'modules': {'jobs': 3},
      };

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('maps jobs to 3'));
    });

    test('a folder outside lib/', () {
      // Arrange
      const options = <String, Object?>{
        'modules': {'jobs': 'test/jobs/'},
      };

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('lies in lib/'));
    });

    test('a folder that climbs out of lib/', () {
      // Arrange
      const options = <String, Object?>{
        'modules': {'jobs': 'lib/../test/'},
      };

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('lies in lib/'));
    });

    test('a folder inside the folder of another module', () {
      // Arrange
      const options = <String, Object?>{
        'modules': {'all': 'lib/src/', 'jobs': 'lib/src/jobs/'},
      };

      // Act
      TableModules read() => TableModules.fromOptions(options);

      // Assert
      expect(read, refusal('lib/src/jobs/ of the module jobs lies in'));
    });
  });

  group('a library declares tables', () {
    late TablesFixture fixture;

    setUpAll(() async => fixture = await TablesFixture.create());
    tearDownAll(() => fixture.dispose());

    test('with a @Table class', () async {
      // Arrange
      final library = await fixture.library(
        scenario: 'stray',
        file: 'note.dart',
        source: simpleModel(className: 'Note', fields: ['final String text;']),
      );

      // Act
      final isDeclaring = PackageReader.declares(library);

      // Assert
      expect(isDeclaring, isTrue);
    });

    test('with a @MigrationStep function', () async {
      // Arrange
      final library = await fixture.library(
        scenario: 'stray',
        file: 'steps.dart',
        source: stepsFile(
          '@MigrationStep(2)\n'
          'void migrateTo2(CommonDatabase database) {}',
        ),
      );

      // Act
      final isDeclaring = PackageReader.declares(library);

      // Assert
      expect(isDeclaring, isTrue);
    });

    test('not when it only names Table in its text', () async {
      // Arrange
      final library = await fixture.library(
        scenario: 'stray',
        file: 'plain.dart',
        source:
            '/// Not a Table(), only its name.\n'
            'final class Plain {\n'
            '  const Plain();\n'
            '}\n',
      );

      // Act
      final isDeclaring = PackageReader.declares(library);

      // Assert
      expect(isDeclaring, isFalse);
    });
  });
}
