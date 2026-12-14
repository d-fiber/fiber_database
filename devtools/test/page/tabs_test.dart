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

import 'package:fiber_database_devtools/src/model/logged_statement.dart';
import 'package:fiber_database_devtools/src/model/module_info.dart';
import 'package:fiber_database_devtools/src/model/rows_page.dart';
import 'package:fiber_database_devtools/src/model/table_info.dart';
import 'package:fiber_database_devtools/src/page/statements/statements_tab.dart';
import 'package:fiber_database_devtools/src/page/tables/tables_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the tables tab opens the first page of a table tapped and '
      'the next page from the rows', (tester) async {
    // Arrange
    final opened = <String>[];
    const rows = RowsPage(
      table: 'notes_notes',
      total: 120,
      offset: 0,
      columns: ['id', 'text'],
      rows: [
        ['1', 'Buy milk'],
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TablesTab(
            modules: const [
              ModuleInfo(
                name: 'notes',
                version: 2,
                tables: [TableInfo(name: 'notes_notes', rows: 120)],
              ),
            ],
            rows: rows,
            onOpen: (table, offset) => opened.add('$table $offset'),
          ),
        ),
      ),
    );

    // Act
    await tester.tap(find.text('notes_notes').first);
    await tester.tap(find.byIcon(Icons.chevron_right));

    // Assert
    expect(find.text('version 2'), findsOneWidget);
    expect(find.text('Buy milk'), findsOneWidget);
    expect(opened, ['notes_notes 0', 'notes_notes 50']);
  });

  testWidgets('the statements tab lists the statements and turns the log '
      'on', (tester) async {
    // Arrange
    final toggles = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatementsTab(
            statements: [LoggedStatement(sql: 'SELECT 1', micros: 12, at: DateTime.utc(2026))],
            isLogging: false,
            onLoggingChanged: toggles.add,
          ),
        ),
      ),
    );

    // Act
    await tester.tap(find.byType(Switch));

    // Assert
    expect(find.text('SELECT 1'), findsOneWidget);
    expect(find.text('12 µs'), findsOneWidget);
    expect(toggles, [true]);
  });
}
