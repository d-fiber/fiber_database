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
import 'package:sqlite3/sqlite3.dart' hide Database;

import '../../support/builder/history_replay.dart';
import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.schema.g.dart' as notes;
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/stress/database.schema.g.dart' as stress;
import '../../support/tables/stress/database.tables.g.dart';
import '../../support/test_module.dart';

void main() {
  late LeaseTracker leases;
  late DatabaseFolder folder;

  setUp(() {
    leases = LeaseTracker();
    folder = DatabaseFolder();
  });

  tearDown(() {
    leases.release();
    folder.delete();
  });

  for (var version = 0; version < notes.databaseHistory.versions.length; version++) {
    test('an encrypted database of the notes at version $version upgrades '
        'to the schema of a new install of the last version', () async {
      // Arrange
      final old = await Database.open(
        module: TestModule(name: 'notes', migrations: NotesTables.module.migrations.sublist(0, version)),
        database: await folder.open(),
      );
      if (version > 0) {
        old.database.execute(
          'INSERT INTO notes_notes (${version < 3 ? 'body' : 'text'}) '
          "VALUES ('kept')",
        );
      }
      old.release();

      // Act
      final tables = await initializeNotes(leases: leases, database: await folder.open());

      // Assert
      expect(schemaOf(database: tables.database, prefix: 'notes_'), schemaOfLastVersion(notes.databaseHistory));
      expect(tables.notes.all.count(), version > 0 ? 1 : 0);
    });
  }

  test('a new install of the stress module has the schema of its last '
      'version', () async {
    // Arrange
    final database = sqlite3.openInMemory();

    // Act
    final lease = await leases.open(module: StressTables.module, database: database);

    // Assert
    expect(schemaOf(database: lease.database, prefix: 'stress_'), schemaOfLastVersion(stress.databaseHistory));
  });
}
