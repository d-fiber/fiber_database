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

import 'package:fiber_database_devtools/src/service/inspector_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the modules, the rows and the statements read the answers of the '
      'app', () async {
    // Arrange
    final calls = <String>[];
    final service = InspectorService((method, parameters) async {
      calls.add('$method $parameters');
      return switch (method) {
        'ext.database.modules' => {
          'open': true,
          'modules': [
            {
              'name': 'notes',
              'version': 2,
              'tables': [
                {'name': 'notes_notes', 'rows': 3},
              ],
            },
          ],
        },
        'ext.database.rows' => {
          'table': 'notes_notes',
          'total': 3,
          'offset': 0,
          'columns': ['id', 'text'],
          'rows': [
            [1, null],
          ],
        },
        _ => {
          'enabled': true,
          'queries': [
            {'sql': 'SELECT 1', 'micros': 12, 'at': '2026-11-30T10:00:00Z'},
          ],
        },
      };
    });

    // Act
    final modules = await service.modules();
    final rows = await service.rows(table: 'notes_notes', offset: 0);
    final statements = await service.statements(isEnabled: true);

    // Assert
    expect(modules.single.tables.single.rows, 3);
    expect(rows.rows.single, ['1', 'null']);
    expect(statements.single.micros, 12);
    expect(calls.last, 'ext.database.queries {enable: true}');
  });

  test('a closed database has no module', () async {
    // Arrange
    final service = InspectorService((method, parameters) async => {'open': false, 'modules': <Object>[]});

    // Act
    final modules = await service.modules();

    // Assert
    expect(modules, isEmpty);
  });
}
