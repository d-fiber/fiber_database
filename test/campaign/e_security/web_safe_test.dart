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

/// Runs on every platform, the web included:
/// `flutter test --platform chrome test/campaign/e_security/web_safe_test.dart`.
void main() {
  test('a new key is random on every platform', () {
    // Arrange
    final keys = <String>{};

    // Act
    for (var index = 0; index < 200; index++) {
      keys.add(DatabaseKey.generate().hex);
    }

    // Assert
    expect(keys, hasLength(200));
    expect(keys, everyElement(matches(RegExp(r'^[0-9a-f]{64}$'))));
  });

  test('a module name is checked the same way on every platform', () {
    // Arrange
    const name = 'notes; DROP TABLE x';

    // Act
    void create() => ModuleName(name);

    // Assert
    expect(create, throwsA(isA<DatabaseInvalidModuleNameError>()));
  });

  test('a backup decoded on every platform keeps texts written like SQL', () {
    // Arrange
    final json = {
      'format': ModuleExport.currentFormat,
      'module': 'notes',
      'version': 1,
      'tables': [
        {
          'table': 'notes_folders',
          'columns': ['id', 'name'],
          'rows': [
            [1, "'); DROP TABLE x; --"],
          ],
        },
      ],
    };

    // Act
    final backup = ModuleExport.fromJson(json);

    // Assert
    expect(backup.tables.single.rows.single.last, "'); DROP TABLE x; --");
  });
}
