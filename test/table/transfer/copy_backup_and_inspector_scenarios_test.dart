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

import 'dart:convert';
import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:fiber_database/src/devtools/database_inspector.dart';
import 'package:fiber_database/src/devtools/query_log.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog/label.dart';
import '../../support/tables/catalog/memo.dart';
import '../../support/tables/catalog/shelf.dart';
import '../../support/tables/catalog_bed.dart';

void main() {
  late LeaseTracker leases;
  late CatalogTables db;

  setUp(() async {
    leases = LeaseTracker();
    db = await initializeCatalog(leases);
  });

  tearDown(() => leases.release());

  group('copies and equality', () {
    test('copyWith keeps the fields left out and empties a nullable field '
        'with a function that answers null', () {
      // Arrange
      const shelf = Shelf(id: 'a', name: 'n', parent: Ref<Shelf>('p'));

      // Act
      final renamed = shelf.copyWith(name: 'm');
      final orphan = shelf.copyWith(parent: () => null);

      // Assert
      expect(renamed.parent, shelf.parent);
      expect(renamed.name, 'm');
      expect(orphan.parent, isNull);
      expect(orphan.name, 'n');
    });

    test('a model with its generated equality equals a row of the same '
        'values', () {
      // Arrange
      final label = db.labels.insert(const LabelDraft('x')).orThrow();

      // Act
      final read = db.labels.key(label.id).get();

      // Assert
      expect(read, label);
      expect(read.hashCode, label.hashCode);
      expect(label, isNot(Label(id: label.id, name: 'y')));
      expect(const Ref<Shelf>('a'), const Ref<Shelf>('a'));
    });
  });

  group('backups', () {
    test('a module exported is imported in another database as it was', () async {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'Notre-Dame', isbn: '978-2-07-036024-5');
      db.memos.insert(const MemoDraft('kept')).orThrow();
      final deleted = db.memos.insert(const MemoDraft('gone')).orThrow();
      db.memos.key(deleted.id).delete().orThrow();
      final text = db.exportJson().encode();
      leases.release();
      final other = await initializeCatalog(leases);

      // Act
      final result = other.importJson(ModuleExport.fromJson(jsonDecode(text) as Map<String, Object?>));

      // Assert
      expect(result, isA<Transferred>());
      expect(other.writers.all.get().single.name, 'Hugo');
      expect(other.novels.search('notre').get().single.isbn, '978-2-07-036024-5');
      expect(other.memos.all.get().single.text, 'kept');
      expect(other.memos.trashed.get().single.text, 'gone');
    });

    test('an import of another module, another version, an unknown table or '
        'column, or a broken row keeps nothing', () {
      // Arrange
      writerOf(db: db, name: 'Hugo');
      final good = db.exportJson();
      ModuleExport changed({String? module, int? version, List<TableExport>? tables}) =>
          ModuleExport(module: module ?? good.module, version: version ?? good.version, tables: tables ?? good.tables);

      // Act
      final results = [
        db.importJson(changed(module: 'other')),
        db.importJson(changed(version: good.version + 1)),
        db.importJson(
          changed(
            tables: const [TableExport(table: 'catalog_ghosts', columns: [], rows: [])],
          ),
        ),
        db.importJson(
          changed(
            tables: const [
              TableExport(
                table: 'catalog_memos',
                columns: ['nope'],
                rows: [
                  ['x'],
                ],
              ),
            ],
          ),
        ),
        db.importJson(
          changed(
            tables: const [
              TableExport(
                table: 'catalog_novels',
                columns: ['id', 'title', 'writer_id'],
                rows: [
                  [1, 'orphan', 99],
                ],
              ),
            ],
          ),
        ),
      ];

      // Assert
      expect(
        [for (final result in results) (result as TransferRejected).problem],
        [
          TransferProblem.module,
          TransferProblem.version,
          TransferProblem.table,
          TransferProblem.column,
          TransferProblem.constraint,
        ],
      );
      expect(db.writers.all.count(), 1);
    });

    test('a table exported is merged by its key into its table', () {
      // Arrange
      final memo = db.memos.insert(const MemoDraft('a')).orThrow();
      final export = db.memos.exportJson();
      db.memos.update(Memo(id: memo.id, text: 'changed')).orThrow();
      db.memos.insert(const MemoDraft('b')).orThrow();

      // Act
      final result = db.memos.importJson(export);

      // Assert
      expect((result as Transferred).rows, 1);
      expect(db.memos.all.get().map((row) => row.text), ['a', 'b']);
    });

    test('bytes and infinite numbers survive the JSON, and a backup of '
        'another format is refused', () {
      // Arrange
      final table = TableExport(
        table: 't',
        columns: const ['a', 'b', 'c'],
        rows: [
          [
            Uint8List.fromList([0, 1, 255]),
            double.infinity,
            null,
          ],
        ],
      );

      // Act
      final back = TableExport.fromJson(jsonDecode(jsonEncode(table.toJson())) as Map<String, Object?>);

      // Assert
      expect(back.rows.single[0], Uint8List.fromList([0, 1, 255]));
      expect(back.rows.single[1], double.infinity);
      expect(back.rows.single[2], isNull);
      expect(() => ModuleExport.fromJson(const {'format': 99}), throwsFormatException);
      expect(() => TableExport.fromJson(const {'table': 1}), throwsFormatException);
    });
  });

  group('inspector', () {
    test('the inspector lists the modules, their tables and their rows', () {
      // Arrange
      writerOf(db: db, name: 'Hugo');

      // Act
      final modules = databaseInspector.modules(db.database);
      final rows = databaseInspector.rows(database: db.database, table: 'catalog_writers', offset: 0, limit: 10);

      // Assert
      final catalog = (modules['modules']! as List<Object?>).cast<Map<String, Object?>>().singleWhere(
        (module) => module['name'] == 'catalog',
      );
      expect(catalog['version'], 2);
      final writers = (catalog['tables']! as List<Object?>).cast<Map<String, Object?>>().singleWhere(
        (table) => table['name'] == 'catalog_writers',
      );
      expect(writers['rows'], 1);
      expect(rows['total'], 1);
      expect((rows['columns']! as List<Object?>).first, 'id');
      expect(jsonEncode(rows), contains('Hugo'));
      expect(databaseInspector.modules(null)['open'], isFalse);
      expect(
        () => databaseInspector.rows(database: db.database, table: 'x; DROP', offset: 0, limit: 1),
        throwsArgumentError,
      );
    });

    test('the log keeps the statements of the typed tables with their '
        'timings once it is on, the newest first', () {
      // Arrange
      queryLog.clear();
      queryLog.isEnabled = true;
      addTearDown(() {
        queryLog.isEnabled = false;
        queryLog.clear();
      });

      // Act
      writerOf(db: db, name: 'Hugo');
      db.writers.all.get();
      final queries = databaseInspector.queries();

      // Assert
      final entries = (queries['queries']! as List<Object?>).cast<Map<String, Object?>>();
      expect(queries['enabled'], isTrue);
      expect(entries.first['sql'], startsWith('SELECT'));
      expect(entries.first['micros'], isA<int>());
    });
  });
}
