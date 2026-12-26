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
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/catalog/database.tables.g.dart';
import '../../support/tables/catalog_bed.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes_bed.dart';

/// Texts that would change a statement if they ever reached its SQL.
const List<String> _attacks = [
  "'); DROP TABLE notes_folders; --",
  '"; DROP TABLE notes_folders; --',
  "' OR '1'='1",
  'x" OR 1=1 --',
  r"\'); DELETE FROM notes_folders; --",
  '%',
  '_',
  r'\',
  '*',
  '"',
  'NEAR(a b)',
  'title:x',
  '^start',
  'a OR b',
  'NOT a',
  '\u0000',
  '])}',
];

void main() {
  late LeaseTracker leases;

  setUp(() => leases = LeaseTracker());

  tearDown(() => leases.release());

  group('values', () {
    late NotesTables db;

    setUp(() async => db = await initializeNotes(leases: leases));

    test('a text written like SQL is stored and read back as it is', () {
      // Arrange
      final written = _attacks.map((attack) => db.folders.insert(FolderDraft('name $attack')).orThrow()).toList();

      // Act
      final read = db.folders.all.get();

      // Assert
      expect(read.map((folder) => folder.name), written.map((folder) => folder.name).toList());
      expect(hasTable(database: db.lease.database, name: 'notes_folders'), isTrue);
    });

    test('an equality on a text written like SQL finds only that row', () {
      // Arrange
      db.folders.insert(const FolderDraft('plain')).orThrow();
      for (final attack in _attacks) {
        db.folders.insert(FolderDraft(attack)).orThrow();
      }

      // Act
      final found = _attacks.map((attack) => db.folders.where((f) => f.name.eq(attack)).get()).toList();

      // Assert
      for (var index = 0; index < _attacks.length; index++) {
        expect(found[index].single.name, _attacks[index]);
      }
    });

    test('containsIgnoringCase takes % _ and backslash as plain letters', () {
      // Arrange
      db.folders.insert(const FolderDraft('100% sure')).orThrow();
      db.folders.insert(const FolderDraft('1000 sure')).orThrow();
      db.folders.insert(const FolderDraft('snake_case')).orThrow();
      db.folders.insert(const FolderDraft('snakeXcase')).orThrow();
      db.folders.insert(const FolderDraft(r'C:\Path')).orThrow();
      db.folders.insert(const FolderDraft('C:Path')).orThrow();

      // Act
      List<String> find(String text) =>
          db.folders.where((f) => f.name.containsIgnoringCase(text)).get().map((folder) => folder.name).toList();

      // Assert
      expect(find('0%'), ['100% sure']);
      expect(find('E_C'), ['snake_case']);
      expect(find(r'c:\p'), [r'C:\Path']);
      expect(find('%'), ['100% sure']);
    });

    test('like takes the pattern of the caller, still bound as a value', () {
      // Arrange
      db.folders.insert(const FolderDraft('alpha')).orThrow();
      db.folders.insert(const FolderDraft('beta')).orThrow();

      // Act
      final every = db.folders.where((f) => f.name.like('%')).count();
      final attack = db.folders.where((f) => f.name.like("%' OR '1'='1")).count();

      // Assert
      expect(every, 2);
      expect(attack, 0);
    });

    test('isIn of many texts bound as one JSON array matches each text '
        'exactly, quotes and brackets included', () {
      // Arrange
      final names = [for (var index = 0; index < 150; index++) '${_attacks[index % _attacks.length]} #$index'];
      for (final name in names) {
        db.folders.insert(FolderDraft(name)).orThrow();
      }
      db.folders.insert(const FolderDraft('outsider')).orThrow();

      // Act
      final found = db.folders.where((f) => f.name.isIn(names)).count();
      final none = db.folders.where((f) => f.name.isIn(names.map((n) => '$n!').toList())).count();

      // Assert
      expect(found, 150);
      expect(none, 0);
    });
  });

  group('search', () {
    late CatalogTables db;

    setUp(() async => db = await initializeCatalog(leases));

    test('a search made of FTS operators and quotes never fails and finds '
        'the words', () {
      // Arrange
      final hugo = writerOf(db: db, name: 'Hugo');
      novelOf(db: db, writer: hugo, title: 'Near the start');

      // Act
      final results = {for (final attack in _attacks) attack: db.novels.search(attack).get().length};
      final quoted = db.novels.search('"near" start*').get();

      // Assert
      expect(results.values, everyElement(lessThanOrEqualTo(1)));
      expect(results['NEAR(a b)'], 0);
      expect(results['^start'], 1);
      expect(quoted.single.title, 'Near the start');
    });
  });

  group('backups', () {
    late NotesTables db;

    setUp(() async => db = await initializeNotes(leases: leases));

    test('a table backup of the table of the module versions is refused '
        'and leaves the versions as they were', () {
      // Arrange
      const crafted = TableExport(
        table: 'app_database_modules',
        columns: ['name', 'version'],
        rows: [
          ['notes', 999],
        ],
      );

      // Act
      final result = db.folders.importJson(crafted);

      // Assert
      expect(result, isA<TransferRejected>().having((rejected) => rejected.problem, 'problem', TransferProblem.table));
      expect(Database.versionOf(ModuleName('notes')), NotesTables.module.version);
    });

    test('a table backup of another table of the same module is refused', () {
      // Arrange
      const crafted = TableExport(
        table: 'notes_labels',
        columns: ['id', 'name'],
        rows: [
          [1, 'smuggled'],
        ],
      );

      // Act
      final result = db.folders.importJson(crafted);

      // Assert
      expect(result, isA<TransferRejected>());
      expect(db.labels.all.count(), 0);
    });

    test('a row with fewer or more values than columns is refused, not '
        'thrown', () {
      // Arrange
      db.folders.insert(const FolderDraft('kept')).orThrow();
      const short = TableExport(
        table: 'notes_folders',
        columns: ['id', 'name'],
        rows: [
          [7, 'fine'],
          [8],
        ],
      );
      const long = TableExport(
        table: 'notes_folders',
        columns: ['id', 'name'],
        rows: [
          [9, 'x', 'extra'],
        ],
      );

      // Act
      final shortResult = db.folders.importJson(short);
      final longResult = db.folders.importJson(long);
      final moduleResult = db.importJson(
        ModuleExport(module: 'notes', version: NotesTables.module.version, tables: const [short]),
      );

      // Assert
      for (final result in [shortResult, longResult, moduleResult]) {
        expect(
          result,
          isA<TransferRejected>().having((rejected) => rejected.problem, 'problem', TransferProblem.constraint),
        );
      }
      expect(db.folders.all.get().single.name, 'kept');
    });

    test('a value that is no column value is refused, not thrown', () {
      // Arrange
      final crafted = TableExport(
        table: 'notes_folders',
        columns: const ['id', 'name'],
        rows: [
          [1, DateTime(2026)],
          const [2, Object()],
          const [3, true],
        ],
      );

      // Act
      final result = db.folders.importJson(crafted);

      // Assert
      expect(result, isA<TransferRejected>());
      expect(db.folders.all.count(), 0);
    });

    test('a column name written like SQL is refused before any SQL runs', () {
      // Arrange
      final crafted = {
        'format': ModuleExport.currentFormat,
        'module': 'notes',
        'version': NotesTables.module.version,
        'tables': [
          {
            'table': 'notes_folders',
            'columns': ['id', 'name) VALUES (1, 2); DROP TABLE notes_notes; --'],
            'rows': [
              [1, 'x'],
            ],
          },
        ],
      };

      // Act
      final result = db.importJson(ModuleExport.fromJson(crafted));

      // Assert
      expect(result, isA<TransferRejected>().having((rejected) => rejected.problem, 'problem', TransferProblem.column));
      expect(hasTable(database: db.lease.database, name: 'notes_notes'), isTrue);
    });

    test('a table name written like SQL is refused before any SQL runs', () {
      // Arrange
      const crafted = TableExport(
        table: 'notes_folders"; DROP TABLE notes_notes; --',
        columns: ['id'],
        rows: [
          [1],
        ],
      );

      // Act
      final tableResult = db.folders.importJson(crafted);
      final moduleResult = db.importJson(
        ModuleExport(module: 'notes', version: NotesTables.module.version, tables: const [crafted]),
      );

      // Assert
      expect(tableResult, isA<TransferRejected>());
      expect(moduleResult, isA<TransferRejected>());
      expect(hasTable(database: db.lease.database, name: 'notes_notes'), isTrue);
    });

    test('a module backup naming a table of the database itself is refused', () {
      // Arrange
      final crafted = ModuleExport(
        module: 'notes',
        version: NotesTables.module.version,
        tables: const [
          TableExport(
            table: 'app_database_modules',
            columns: ['name', 'version'],
            rows: [
              ['notes', 999],
            ],
          ),
        ],
      );

      // Act
      final result = db.importJson(crafted);

      // Assert
      expect(result, isA<TransferRejected>());
      expect(Database.versionOf(ModuleName('notes')), NotesTables.module.version);
    });

    test('a backup decoded from text written like SQL keeps the text', () {
      // Arrange
      for (final attack in _attacks) {
        db.folders.insert(FolderDraft(attack)).orThrow();
      }
      final text = db.exportJson().encode();
      db.lease.database.execute('DELETE FROM notes_folders');

      // Act
      final result = db.importJson(ModuleExport.fromJson(jsonDecode(text) as Map<String, Object?>));

      // Assert
      expect(result, isA<Transferred>());
      expect(db.folders.all.get().map((folder) => folder.name), _attacks);
    });

    test('bytes in a crafted backup are only ever bound', () {
      // Arrange
      final crafted = TableExport(
        table: 'notes_folders',
        columns: const ['id', 'name'],
        rows: [
          [1, Uint8List.fromList(utf8.encode("'); DROP TABLE x; --"))],
        ],
      );

      // Act
      final result = db.folders.importJson(crafted);

      // Assert
      expect(result, isA<TransferRejected>());
      expect(db.folders.all.count(), 0);
    });
  });

  group('names', () {
    test('a module name written like SQL is refused', () {
      // Arrange
      const names = [
        'x; DROP TABLE app_database_modules',
        'x"',
        "x'",
        'X',
        '1x',
        '_x',
        'é',
        'x-y',
        'x y',
        '',
        'app_database',
      ];

      // Act
      final creations = names
          .map(
            (name) =>
                () => ModuleName(name),
          )
          .toList();

      // Assert
      for (final create in creations) {
        expect(create, throwsA(isA<DatabaseInvalidModuleNameError>()));
      }
    });

    test('an identifier with a quote, a space or a capital never reaches '
        'the SQL', () {
      // Arrange
      const names = ['a"b', 'a b', 'A', 'a;b', 'a--', 'é', '', '1a', 'a\u0000'];

      // Act
      final valid = names.where(sqlIdentifier.isValid);

      // Assert
      expect(valid, isEmpty);
      for (final name in names) {
        expect(() => sqlIdentifier.quote(name), throwsFormatException);
      }
    });

    test('the inspector refuses a table name written like SQL', () async {
      // Arrange
      final db = await initializeNotes(leases: leases);

      // Act
      Object? error;
      try {
        databaseInspector.rows(
          database: db.lease.database,
          table: 'notes_folders"; DROP TABLE notes_notes; --',
          offset: 0,
          limit: 10,
        );
      } on Object catch (caught) {
        error = caught;
      }

      // Assert
      expect(error, isNotNull);
      expect(hasTable(database: db.lease.database, name: 'notes_notes'), isTrue);
    });

    test('a key that would end the key pragma is never a key', () {
      // Arrange
      final texts = ["'; ATTACH DATABASE '/tmp/x' AS x; --", "${'a' * 63}'", '${'a' * 64} ', 'g' * 64, 'a' * 65];

      // Act
      final keys = texts.map(DatabaseKey.tryParse);

      // Assert
      expect(keys, everyElement(isNull));
    });
  });
}
