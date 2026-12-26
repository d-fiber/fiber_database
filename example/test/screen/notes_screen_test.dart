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

import 'package:database_example/src/screen/notes_screen.dart';
import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/encrypted_notes.dart';

void main() {
  testWidgets('the screen adds, filters, pins and deletes notes', (tester) async {
    final file = EncryptedNotes();
    addTearDown(file.delete);
    final tables = await tester.runAsync(file.initializeTables);
    await tester.pumpWidget(MaterialApp(home: NotesScreen(tables: tables!)));
    for (final text in ['Buy milk', 'Call Ada']) {
      await tester.enterText(find.byKey(const Key('new note')), text);
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Pin').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pinned only'));
    await tester.pumpAndSettle();
    final pinnedOnly = find.byType(ListTile).evaluate().length;
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    final afterDelete = find.byType(ListTile).evaluate().length;
    await tester.pumpWidget(const SizedBox());

    expect(pinnedOnly, 1);
    expect(afterDelete, 0);
    expect(Database.isInitialized.value, isFalse);
  });
}
