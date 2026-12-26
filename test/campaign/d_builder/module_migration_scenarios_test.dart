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
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../../support/scenario_support.dart';
import '../../support/test_module.dart';
import 'tables/vault/database.tables.g.dart';

const DatabaseMigration _parentAndChild = DatabaseMigration.sql([
  'CREATE TABLE m_parents (id INTEGER NOT NULL PRIMARY KEY, name TEXT NOT NULL) STRICT',
  'CREATE TABLE m_children (id INTEGER NOT NULL PRIMARY KEY, parent_id INTEGER NOT NULL REFERENCES m_parents (id) ON DELETE CASCADE) STRICT',
  "INSERT INTO m_parents VALUES (1, 'a'), (2, 'b')",
  'INSERT INTO m_children VALUES (10, 1), (20, 1), (30, 2)',
]);

/// The copy of `m_parents` into a new table, as a change of its key or of
/// WITHOUT ROWID needs it.
const DatabaseMigration _copyParents = DatabaseMigration.sql([
  'CREATE TABLE m_parents_new (id INTEGER NOT NULL PRIMARY KEY, name TEXT NOT NULL) STRICT, WITHOUT ROWID',
  'INSERT INTO m_parents_new SELECT id, name FROM m_parents',
  'DROP TABLE m_parents',
  'ALTER TABLE m_parents_new RENAME TO m_parents',
]);

void main() {
  late LeaseTracker leases;
  late CommonDatabase file;

  setUp(() async {
    leases = LeaseTracker();
    file = sqlite3.openInMemory();
    await leases.open(
      module: TestModule(name: 'keep', migrations: const []),
      database: file,
    );
  });

  tearDown(() => leases.release());

  bool foreignKeysOn() => file.select('PRAGMA foreign_keys').single.values.first == 1;

  group('the foreign keys during a migration', () {
    test(
      'a table copied into a new one keeps the rows that refer to it, instead of losing them to a cascade',
      () async {
        // Arrange
        await leases.open(
          module: TestModule(name: 'm', migrations: const [_parentAndChild]),
        );

        // Act
        await leases.open(
          module: TestModule(name: 'm', migrations: const [_parentAndChild, _copyParents]),
        );

        // Assert
        expect(countRows(database: file, table: 'm_children'), 3);
        expect(file.select('PRAGMA foreign_key_check'), isEmpty);
        expect(foreignKeysOn(), isTrue);
      },
    );

    test(
      'a step that leaves a row referring to no row fails, keeps nothing, and turns the foreign keys back on',
      () async {
        // Arrange
        await leases.open(
          module: TestModule(name: 'm', migrations: const [_parentAndChild]),
        );
        final broken = TestModule(
          name: 'm',
          migrations: const [
            _parentAndChild,
            DatabaseMigration.sql(['DELETE FROM m_parents WHERE id = 1']),
          ],
        );

        // Act
        void take() => Database.lease(broken);

        // Assert
        expect(
          take,
          throwsA(
            isA<DatabaseMigrationError>()
                .having((error) => error.version, 'version', 2)
                .having(
                  (error) => '${error.cause}',
                  'cause',
                  contains(
                    'the steps left rows referring to rows that do not exist, such as '
                    'a row of m_children referring to m_parents',
                  ),
                ),
          ),
        );
        expect(Database.versionOf(broken.name), 1);
        expect(countRows(database: file, table: 'm_parents'), 2);
        expect(foreignKeysOn(), isTrue);
        expect(file.autocommit, isTrue);
      },
    );

    test('a step that deletes rows and the rows referring to them passes', () async {
      // Arrange
      await leases.open(
        module: TestModule(name: 'm', migrations: const [_parentAndChild]),
      );

      // Act
      await leases.open(
        module: TestModule(
          name: 'm',
          migrations: const [
            _parentAndChild,
            DatabaseMigration.sql(['DELETE FROM m_children WHERE parent_id = 1', 'DELETE FROM m_parents WHERE id = 1']),
          ],
        ),
      );

      // Assert
      expect(countRows(database: file, table: 'm_children'), 1);
      expect(foreignKeysOn(), isTrue);
    });

    test('the check reads only the tables of the migrated module and the '
        'tables that refer to them', () async {
      // Arrange
      await leases.open(
        module: TestModule(name: 'm', migrations: const [_parentAndChild]),
      );
      file
        ..execute('PRAGMA foreign_keys = OFF')
        ..execute('DELETE FROM m_parents WHERE id = 2')
        ..execute('PRAGMA foreign_keys = ON');

      // Act
      final lease = await leases.open(
        module: TestModule(
          name: 'other',
          migrations: const [
            DatabaseMigration.sql(['CREATE TABLE other_rows (id INTEGER)']),
          ],
        ),
      );

      // Assert
      expect(Database.versionOf(lease.module.name), 1);
    });

    test('the writes of the typed tables after a migration still cascade', () async {
      // Arrange
      await leases.open(
        module: TestModule(name: 'm', migrations: const [_parentAndChild, _copyParents]),
      );

      // Act
      file.execute('DELETE FROM m_parents WHERE id = 1');

      // Assert
      expect(countRows(database: file, table: 'm_children'), 1);
    });
  });

  group('the seeds of the generated tables', () {
    test(
      'a new install inserts the seeds of version 2 in the table of version 3, whose column came after them',
      () async {
        // Act
        final db = VaultTables();
        await db.initialize(database: sqlite3.openInMemory());
        addTearDown(db.dispose);

        // Assert
        expect(db.folders.all.get().map((folder) => '${folder.name} ${folder.color}'), ['Inbox null', 'Archive null']);
      },
    );

    test('a database at version 1 upgrades to version 3 with the seeds', () async {
      // Arrange
      final migrations = VaultTables.module.migrations;
      await leases.open(
        module: TestModule(name: 'vault', migrations: migrations.sublist(0, 1)),
      );
      final db = VaultTables();
      await db.initialize();
      addTearDown(db.dispose);

      // Act
      final names = db.folders.all.get().map((folder) => folder.name);

      // Assert
      expect(names, ['Inbox', 'Archive']);
      expect(Database.versionOf(VaultTables.module.name), 3);
    });

    test('a database at version 2, seeded by the build of version 2, does '
        'not seed again', () async {
      // Arrange
      final migrations = VaultTables.module.migrations;
      final seeded = migrations[1] as SeededMigration;
      await leases.open(
        module: TestModule(
          name: 'vault',
          migrations: [
            migrations.first,
            DatabaseMigration.code((database) {
              seeded.step.applyTo(database);
              database.execute(
                "INSERT INTO vault_folders (name) VALUES ('Inbox'), "
                "('Archive')",
              );
            }),
          ],
        ),
      );
      final db = VaultTables();
      await db.initialize();
      addTearDown(db.dispose);

      // Act
      final names = db.folders.all.get().map((folder) => folder.name);

      // Assert
      expect(names, ['Inbox', 'Archive']);
      expect(Database.versionOf(VaultTables.module.name), 3);
    });

    test('the seeds run after the last missing step, in the order of their versions, and a failing seed names its version and keeps nothing', () async {
      // Arrange
      final runs = <String>[];
      DatabaseMigration seeded({required int version, bool isFailing = false}) => DatabaseMigration.seeded(
        step: DatabaseMigration.code((_) => runs.add('step $version')),
        seeds: (_) {
          runs.add('seed $version');
          if (isFailing) throw StateError('seed $version');
        },
      );
      final steps = [
        seeded(version: 1),
        DatabaseMigration.code((_) => runs.add('step 2')),
        seeded(version: 3, isFailing: true),
        const DatabaseMigration.sql(['CREATE TABLE s_late (id INTEGER)']),
      ];

      // Act
      void take() => Database.lease(TestModule(name: 's', migrations: steps));

      // Assert
      expect(take, throwsA(isA<DatabaseMigrationError>().having((error) => error.version, 'version', 3)));
      expect(runs, ['step 1', 'step 2', 'step 3', 'seed 1', 'seed 3']);
      expect(hasTable(database: file, name: 's_late'), isFalse);
      expect(Database.versionOf(ModuleName('s')), 0);
    });

    test('a seeded step run on its own runs its step, then its seeds', () {
      // Arrange
      final runs = <String>[];
      final step = DatabaseMigration.seeded(
        step: DatabaseMigration.code((_) => runs.add('step')),
        seeds: (_) => runs.add('seeds'),
      );

      // Act
      step.applyTo(file);

      // Assert
      expect(runs, ['step', 'seeds']);
    });
  });

  group('several modules', () {
    test(
      'two modules migrating in the same start each keep their own steps, the failure of one leaving the other alone',
      () async {
        // Arrange
        final good = TestModule(
          name: 'good',
          migrations: [
            for (var version = 0; version < 5; version++)
              DatabaseMigration.sql(['CREATE TABLE good_$version (id INTEGER) STRICT']),
          ],
        );
        final bad = TestModule(
          name: 'bad',
          migrations: [
            const DatabaseMigration.sql(['CREATE TABLE bad_0 (id INTEGER)']),
            DatabaseMigration.code((_) => throw const FormatException('no')),
          ],
        );

        // Act
        final results = await Future.wait([
          Database.open(module: good).then<Object>(leases.track),
          Database.open(module: bad).then<Object>(leases.track, onError: (Object error) => error),
        ]);

        // Assert
        expect(results.first, isA<DatabaseLease>());
        expect(results.last, isA<DatabaseMigrationError>());
        expect(Database.versionOf(good.name), 5);
        expect(Database.versionOf(bad.name), 0);
        expect(hasTable(database: file, name: 'bad_0'), isFalse);
      },
    );

    test(
      'a database newer than the module refuses the lease, and leaves its tables and the other modules alone',
      () async {
        // Arrange
        await leases.open(
          module: TestModule(name: 'm', migrations: const [_parentAndChild]),
        );
        final older = TestModule(name: 'm', migrations: const []);

        // Act
        void take() => Database.lease(older);

        // Assert
        expect(
          take,
          throwsA(
            isA<DatabaseDowngradeError>()
                .having((error) => error.stored, 'stored', 1)
                .having((error) => error.known, 'known', 0),
          ),
        );
        expect(countRows(database: file, table: 'm_children'), 3);
        expect(Database.versionOf(ModuleName('keep')), 0);
      },
    );
  });
}
