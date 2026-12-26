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

/// The words of the watch family, which `stream()` and "follow" replace.
const List<String> _retiredStreamWords = ['watch', 'watched', 'watcher', 'watching', 'watches', 'watchable'];

/// The names of `dart:core` that end with a scope word and that the
/// generated code may call.
const List<String> _coreNames = ['hashAll', 'hashAllUnordered', 'addAll', 'containsAll', 'replaceAll', 'forEach'];

/// The generated libraries of the tests, which the freshness test keeps
/// equal to what the builder writes, and those of the example.
List<File> _generatedFiles() => [
  for (final folder in ['test', p.join('example', 'lib')])
    ...Directory(folder).listSync(recursive: true).whereType<File>().where((file) => file.path.endsWith('.g.dart')),
];

/// The lower-case words of [identifier], split at each capital letter and
/// each underscore.
List<String> _wordsOf(String identifier) => identifier
    .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (match) => '${match[1]}_${match[2]}')
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => word.toLowerCase())
    .toList();

/// The names of the generated code that break the naming rules: a word of
/// the watch family, an `open` of setup, or a member named after its scope.
List<String> _bannedNamesOf(String code) {
  final identifiers = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]*').allMatches(code).map((match) => match[0]!).toSet();
  return identifiers.where((identifier) {
    final words = _wordsOf(identifier);
    final isRetiredStreamWord = words.any(_retiredStreamWords.contains);
    final isOpen = words.firstOrNull == 'open' || identifier == 'isOpen' || identifier == 'isOpened';
    final isScoped = RegExp(r'^_?[a-z]+(All|Each|Many)$').hasMatch(identifier) && !_coreNames.contains(identifier);
    return isRetiredStreamWord || isOpen || isScoped;
  }).toList();
}

void main() {
  test('the check finds each kind of banned name, and passes the names of dart:core', () {
    // Arrange
    const code = '''
Stream<List<Note>> watchNotes() => notes.watched;
static Future<NotesTables> open() async => NotesTables.openInMemory(isOpen: true);
void deleteAll() => upsertEach(insertMany);
int get hashCode => Object.hashAll([stopwatch, opener]);
''';

    // Act
    final banned = _bannedNamesOf(code);

    // Assert
    expect(banned, [
      'watchNotes',
      'watched',
      'open',
      'openInMemory',
      'isOpen',
      'deleteAll',
      'upsertEach',
      'insertMany',
    ]);
  });

  test('the generated tables hold no watch word, no open of setup and no scoped member', () {
    // Arrange
    final files = _generatedFiles();

    // Act
    final banned = {for (final file in files) file.path: _bannedNamesOf(file.readAsStringSync())}
      ..removeWhere((_, names) => names.isEmpty);

    // Assert
    expect(files.map((file) => p.basename(file.path)), contains('tables.g.dart'));
    expect(files, hasLength(greaterThanOrEqualTo(16)));
    expect(banned, isEmpty);
  });
}
