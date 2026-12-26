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

import 'package:fiber_database/src/builder/history/history_file.dart';
import 'package:fiber_database/src/builder/history/history_writer.dart';
import 'package:fiber_database/src/schema/comparison/migration_draft.dart';
import 'package:fiber_database/src/schema/comparison/schema_comparison.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/column_schema.dart';
import 'package:fiber_database/src/schema/table/foreign_key.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:fiber_database/src/schema/table/table_schema.dart';
import 'package:fiber_database/src/schema/version/module_history.dart';
import 'package:fiber_database/src/schema/version/schema_step.dart';
import 'package:fiber_database/src/schema/version/schema_version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

const ColumnSchema _id = ColumnSchema(
  name: 'id',
  kind: ValueKind.integer,
  isRequired: true,
  isPrimary: true,
  isAutoIncrement: true,
);

const ColumnSchema _text = ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: true);

TableSchema _notes(List<ColumnSchema> columns) => TableSchema(name: 'notes_notes', columns: [_id, ...columns]);

MigrationDraft _draft({required List<TableSchema> previous, required List<TableSchema> current}) =>
    MigrationDraft.of(SchemaComparison(module: 'notes', previous: previous, current: current).differences);

void main() {
  group('the SQL of a table', () {
    test('a STRICT table with its constraints and indexes', () {
      // Arrange
      const table = TableSchema(
        name: 'notes_notes',
        columns: [
          _id,
          ColumnSchema(name: 'title', kind: ValueKind.text, isRequired: true, isUnique: true, defaultSql: "'it''s'"),
          ColumnSchema(
            name: 'folder_id',
            kind: ValueKind.integer,
            isRequired: false,
            isIndexed: true,
            references: ForeignKey(table: 'notes_folders', column: 'id', onDelete: OnChange.cascade),
          ),
        ],
      );

      // Act
      final statements = table.createStatements;

      // Assert
      expect(statements, [
        'CREATE TABLE "notes_notes" ("id" INTEGER PRIMARY KEY AUTOINCREMENT, "title" TEXT NOT NULL DEFAULT \'it\'\'s\', "folder_id" INTEGER REFERENCES "notes_folders" ("id") ON DELETE CASCADE) STRICT',
        'CREATE UNIQUE INDEX "notes_notes_title_unique" ON "notes_notes" ("title")',
        'CREATE INDEX "notes_notes_folder_id_index" ON "notes_notes" ("folder_id")',
      ]);
    });

    test('a key given by the app is required', () {
      // Arrange
      const key = ColumnSchema(name: 'code', kind: ValueKind.text, isRequired: true, isPrimary: true);

      // Act
      final definition = key.definition;

      // Assert
      expect(definition, '"code" TEXT NOT NULL PRIMARY KEY');
    });

    test('each kind has its SQL type', () {
      // Arrange
      const kinds = ValueKind.values;

      // Act
      final types = kinds.map((kind) => kind.sqlType.sql).toList();

      // Assert
      expect(types, ['INTEGER', 'REAL', 'INTEGER', 'TEXT', 'INTEGER', 'INTEGER', 'BLOB', 'TEXT', 'INTEGER']);
    });
  });

  group('the history file', () {
    test('holds each version as const Dart, in order', () {
      // Arrange
      final history = ModuleHistory(
        module: 'notes',
        versions: [
          SchemaVersion(
            version: 1,
            step: const SqlSchemaStep(['CREATE TABLE "notes_notes" (x)']),
            tables: [
              _notes([_text]),
            ],
          ),
          SchemaVersion(
            version: 2,
            step: const CodeSchemaStep('renameBody'),
            tables: [
              _notes([
                const ColumnSchema(
                  name: 'folder_id',
                  kind: ValueKind.integer,
                  isRequired: false,
                  references: ForeignKey(table: 'notes_folders', column: 'id', onDelete: OnChange.cascade),
                ),
              ]),
            ],
          ),
        ],
      );

      // Act
      final code = writeHistory(history: history, languageVersion: Version(3, 11, 0));

      // Assert
      expect(code, startsWith('// GENERATED CODE - DO NOT MODIFY BY HAND\n'));
      expect(code, contains("import 'package:fiber_database/schema_history.dart';"));
      expect(code, contains('const ModuleHistory databaseHistory = ModuleHistory('));
      expect(code, contains("step: SqlSchemaStep(['CREATE TABLE \"notes_notes\" (x)'])"));
      expect(code, contains("step: CodeSchemaStep('renameBody')"));
      expect(code, contains('onDelete: OnChange.cascade'));
      expect(code.indexOf('version: 1,'), lessThan(code.indexOf('version: 2,')));
    });

    test('leaves out the arguments that keep their default', () {
      // Arrange
      final history = ModuleHistory(
        module: 'notes',
        versions: [
          SchemaVersion(
            version: 1,
            step: const SqlSchemaStep([]),
            tables: [
              _notes([_text]),
            ],
          ),
        ],
      );

      // Act
      final code = writeHistory(history: history, languageVersion: Version(3, 11, 0));

      // Assert
      expect(code, contains("ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: true)"));
      expect(code, isNot(contains('isUnique: false')));
      expect(code, isNot(contains('defaultSql: null')));
    });

    test('is one file per package, beside the generated tables', () {
      // Arrange
      const files = [historyPath, 'lib/$tablesFile'];

      // Act
      final folders = files.map((file) => file.substring(0, file.lastIndexOf('/') + 1)).toList();

      // Assert
      expect(files, ['lib/gen/database/schema.g.dart', 'lib/gen/database/tables.g.dart']);
      expect(folders, [outputFolder, outputFolder]);
      expect(historyVariable, 'databaseHistory');
    });
  });

  group('the comparison of two versions', () {
    test('finds nothing between equal tables', () {
      // Arrange
      final tables = [
        _notes([_text]),
      ];

      // Act
      final draft = _draft(previous: tables, current: tables);

      // Assert
      expect(draft.isEmpty, isTrue);
    });

    test('creates a new table with its indexes', () {
      // Arrange
      final added = TableSchema(name: 'notes_tag', columns: [_id, _text.copyIndexed()]);

      // Act
      final draft = _draft(
        previous: [
          _notes([_text]),
        ],
        current: [
          _notes([_text]),
          added,
        ],
      );

      // Assert
      expect(draft.isAutomatic, isTrue);
      expect(draft.statements, added.createStatements);
    });

    test('adds a nullable column, and one with a default', () {
      // Arrange
      const pinned = ColumnSchema(name: 'pinned_at', kind: ValueKind.dateTime, isRequired: false, isIndexed: true);
      const done = ColumnSchema(name: 'done', kind: ValueKind.boolean, isRequired: true, defaultSql: '0');

      // Act
      final draft = _draft(
        previous: [
          _notes([_text]),
        ],
        current: [
          _notes([_text, pinned, done]),
        ],
      );

      // Assert
      expect(draft.statements, [
        'ALTER TABLE "notes_notes" ADD COLUMN "pinned_at" INTEGER',
        'CREATE INDEX "notes_notes_pinned_at_index" ON "notes_notes" ("pinned_at")',
        'ALTER TABLE "notes_notes" ADD COLUMN "done" INTEGER NOT NULL DEFAULT 0',
      ]);
    });

    test('adds and drops an index of an existing column', () {
      // Arrange
      final before = [
        _notes([_text]),
      ];
      final after = [
        _notes([_text.copyIndexed()]),
      ];

      // Act
      final added = _draft(previous: before, current: after);
      final dropped = _draft(previous: after, current: before);

      // Assert
      expect(added.statements, ['CREATE INDEX "notes_notes_text_index" ON "notes_notes" ("text")']);
      expect(dropped.statements, ['DROP INDEX IF EXISTS "notes_notes_text_index"']);
    });

    test('records a new default of an existing column the inserts always '
        'write, with no statement', () {
      // Arrange
      const withDefault = ColumnSchema(name: 'text', kind: ValueKind.text, isRequired: true, defaultSql: "''");

      // Act
      final draft = _draft(
        previous: [
          _notes([_text]),
        ],
        current: [
          _notes([withDefault]),
        ],
      );

      // Assert
      expect(draft.isEmpty, isFalse);
      expect(draft.isAutomatic, isTrue);
      expect(draft.statements, isEmpty);
      expect(draft.changes.single, contains("changes from none to ''"));
    });

    test('notes every change that could lose or misread rows', () {
      // Arrange
      final before = [
        _notes([
          _text,
          const ColumnSchema(name: 'count', kind: ValueKind.integer, isRequired: false),
          const ColumnSchema(name: 'gone', kind: ValueKind.text, isRequired: true),
          const ColumnSchema(name: 'kept', kind: ValueKind.text, isRequired: true),
        ]),
        const TableSchema(name: 'notes_old', columns: [_id]),
      ];
      final after = [
        _notes([
          const ColumnSchema(name: 'text', kind: ValueKind.integer, isRequired: true),
          const ColumnSchema(name: 'count', kind: ValueKind.integer, isRequired: true),
          const ColumnSchema(name: 'kept', kind: ValueKind.text, isRequired: false, isUnique: true),
          const ColumnSchema(name: 'required', kind: ValueKind.text, isRequired: true),
        ]),
      ];

      // Act
      final draft = _draft(previous: before, current: after);

      // Assert
      expect(draft.isAutomatic, isFalse);
      expect(draft.notes, [
        'the column text of notes_notes changes from TEXT (text) to INTEGER (integer)',
        'the column count of notes_notes becomes required',
        'the column kept of notes_notes becomes nullable',
        'the column kept of notes_notes becomes unique, which fails on the rows already stored that hold the same value twice',
        'the column required of notes_notes is new and required with no default, so the rows already stored would have no value for it (make it nullable, or give its constructor parameter a constant default)',
        "the column gone of notes_notes was removed or renamed (a renamed field keeps its column with @ColumnName('gone'), or renames it with @RenamedFrom('gone'))",
        "the table notes_old was removed or renamed (a renamed model keeps its table with @Table(name: 'old'), and a table dropped with its rows is the builder option allow_drop_tables: true)",
      ]);
    });

    test('notes a change of the key and of a reference', () {
      // Arrange
      const reference = ColumnSchema(
        name: 'folder_id',
        kind: ValueKind.integer,
        isRequired: false,
        references: ForeignKey(table: 'notes_folders', column: 'id'),
      );
      const cascading = ColumnSchema(
        name: 'folder_id',
        kind: ValueKind.integer,
        isRequired: false,
        references: ForeignKey(table: 'notes_folders', column: 'id', onDelete: OnChange.cascade),
      );
      const plainKey = ColumnSchema(name: 'id', kind: ValueKind.integer, isRequired: true, isPrimary: true);

      // Act
      final draft = _draft(
        previous: [
          _notes([reference]),
        ],
        current: [
          const TableSchema(name: 'notes_notes', columns: [plainKey, cascading]),
        ],
      );

      // Assert
      expect(draft.notes, [
        'the column id of notes_notes changes whether SQLite gives its keys',
        'the column folder_id of notes_notes changes the row of another table it refers to',
      ]);
    });

    test('notes a new column that SQLite cannot add to a table with rows', () {
      // Arrange
      const key = ColumnSchema(name: 'code', kind: ValueKind.text, isRequired: true, isPrimary: true);
      const reference = ColumnSchema(
        name: 'folder_id',
        kind: ValueKind.integer,
        isRequired: true,
        defaultSql: '1',
        references: ForeignKey(table: 'notes_folders', column: 'id'),
      );
      const unique = ColumnSchema(
        name: 'slug',
        kind: ValueKind.text,
        isRequired: true,
        isUnique: true,
        defaultSql: "''",
      );

      // Act
      final draft = _draft(
        previous: [_notes([])],
        current: [
          _notes([key, reference, unique]),
        ],
      );

      // Assert
      expect(draft.notes, hasLength(3));
      expect(draft.notes[0], contains('is a new primary key'));
      expect(draft.notes[1], contains('refers to another table'));
      expect(draft.notes[2], contains('unique'));
    });
  });
}

extension on ColumnSchema {
  ColumnSchema copyIndexed() => ColumnSchema(
    name: name,
    kind: kind,
    isRequired: isRequired,
    isPrimary: isPrimary,
    isAutoIncrement: isAutoIncrement,
    isUnique: isUnique,
    isIndexed: true,
    defaultSql: defaultSql,
    references: references,
  );
}
