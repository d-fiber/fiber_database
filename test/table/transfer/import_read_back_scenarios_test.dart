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

import '../../support/scenario_support.dart';
import '../../support/tables/catalog_bed.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes_bed.dart';

/// [export] with the value of [column] of every row of the table whose
/// name ends with [table] set to [value].
ModuleExport changed({required ModuleExport export, required String table, required String column, Object? value}) =>
    ModuleExport(
      module: export.module,
      version: export.version,
      tables: [
        for (final each in export.tables)
          if (each.table.endsWith(table))
            TableExport(
              table: each.table,
              columns: each.columns,
              rows: [
                for (final row in each.rows) [...row]..[each.columns.indexOf(column)] = value,
              ],
            )
          else
            each,
      ],
    );

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.release());

  test('an import of an enum index the enum does not have is refused, and the rows stay as they were', () async {
    // Arrange
    final db = await initializeCatalog(leases);
    novelOf(
      db: db,
      writer: writerOf(db: db, name: 'Hugo'),
      title: 'Les Misérables',
    );
    final backup = changed(export: db.exportJson(), table: '_novels', column: 'genre', value: 99);

    // Act
    final result = db.importJson(backup);

    // Assert
    expect(
      result,
      isA<TransferRejected>().having((rejected) => rejected.problem, 'problem', TransferProblem.constraint),
    );
    expect([for (final novel in db.novels.all.get()) novel.title], ['Les Misérables']);
  });

  test('an import of an enum name the enum does not have is refused, and the rows stay as they were', () async {
    // Arrange
    final notes = await initializeNotes(leases: leases);
    notes.notes.insert(const NoteDraft(text: 'Buy milk'));
    final backup = changed(export: notes.exportJson(), table: '_notes', column: 'priority', value: 'bogus');

    // Act
    final result = notes.importJson(backup);

    // Assert
    expect(
      result,
      isA<TransferRejected>().having((rejected) => rejected.problem, 'problem', TransferProblem.constraint),
    );
    expect([for (final note in notes.notes.all.get()) note.text], ['Buy milk']);
  });

  test('an export imported again keeps every row', () async {
    // Arrange
    final notes = await initializeNotes(leases: leases);
    notes.notes.all.insert([for (var index = 0; index < 20; index++) NoteDraft(text: 'note $index')]).orThrow();
    final backup = notes.exportJson();

    // Act
    final result = notes.importJson(backup);

    // Assert
    expect(result, isA<Transferred>());
    expect(notes.notes.all.count(), 20);
  });
}
