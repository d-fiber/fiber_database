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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/builder/analysis.dart';
import '../../support/builder/tables_generation.dart';
import '../../support/tables/generate_tables.dart';

void main() {
  test('the generated tables of the tests are those the builder writes now', () async {
    // Arrange
    final root = Directory.current.path;
    final context = analysisContextOf(root: root, packages: databasePackages());

    // Act
    final built = [
      for (final MapEntry(key: module, value: folder) in tablesFolders.entries)
        await buildTables(context: context, root: root, folder: p.join(root, folder), module: module, isWriting: false),
    ];

    // Assert
    expect(built, hasLength(4));
    for (final library in built) {
      expect(library.added, isEmpty);
      expect(
        library.code,
        File(library.generatedPath).readAsStringSync(),
        reason:
            'run dart run test/support/tables/generate_tables.dart after '
            'a change of the builder',
      );
    }
  });
}
