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

/// The generated libraries of the tests, which the freshness test keeps
/// equal to what the builder writes, and those of the example.
List<File> _generatedFiles() => [
  for (final folder in ['test', p.join('example', 'lib')])
    ...Directory(folder).listSync(recursive: true).whereType<File>().where((file) => file.path.endsWith('.g.dart')),
];

void main() {
  test('every generated library ignores the lints only, with one header line', () {
    // Arrange
    final files = _generatedFiles();

    // Act
    final ignores = {
      for (final file in files)
        file.path: file
            .readAsLinesSync()
            .where((line) => line.contains('ignore_for_file') || line.contains('// ignore:'))
            .toList(),
    }..removeWhere((_, lines) => lines.length == 1 && lines.single == '// ignore_for_file: type=lint');

    // Assert
    expect(files, hasLength(greaterThanOrEqualTo(16)));
    expect(ignores, isEmpty);
  });

  test('the generated tables reach the members they need through generated.dart, not the main library', () {
    // Arrange
    final tables = _generatedFiles().where((file) => file.path.endsWith('tables.g.dart')).toList();

    // Act
    final withoutImport = tables
        .where((file) => !file.readAsStringSync().contains("import 'package:fiber_database/generated.dart' as gen;"))
        .map((file) => file.path)
        .toList();

    // Assert
    expect(tables, hasLength(greaterThanOrEqualTo(8)));
    expect(withoutImport, isEmpty);
  });
}
