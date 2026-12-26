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

import 'dart:math';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/note.dart';
import '../../support/tables/notes_bed.dart';

/// The characters the seeded texts are made of: a NUL, letters of both
/// cases, an accent as a letter and as a combining mark, a right-to-left
/// letter, an emoji, and the wildcards and escape of `LIKE`.
const List<String> _alphabet = ['a', 'b', 'A', 'B', '\u0000', 'é', '\u0301', 'ש', '😀', '%', '_', r'\'];

/// A text of up to [length] characters of [_alphabet], drawn from [random].
String _textOf({required Random random, int length = 4}) =>
    [for (var index = random.nextInt(length) + 1; index > 0; index--) _alphabet[random.nextInt(_alphabet.length)]]
        .join();

/// [text] with the letters from A to Z in lower case, as SQLite folds them.
String _asciiLower(String text) => String.fromCharCodes([
  for (final code in text.codeUnits)
    if (code >= 0x41 && code <= 0x5a) code + 0x20 else code,
]);

/// [text] as SQLite keeps it: each lone surrogate becomes U+FFFD.
String _stored(String text) => String.fromCharCodes([
  for (final rune in text.runes)
    if (rune >= 0xd800 && rune <= 0xdfff) 0xfffd else rune,
]);

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  List<String> texts(FilteredQuery<Note, NoteWhere, NoteUpdates> query) =>
      query.get().map((note) => note.text).toList()..sort();

  group('a text holding a NUL character', () {
    test('startsWith finds the row that starts with the prefix', () {
      // Arrange
      notes.notes.insert(const NoteDraft(text: 'a\u0000b tail'));

      // Act
      final count = notes.notes.where((o) => o.text.startsWith('a\u0000b')).count();

      // Assert
      expect(count, 1);
    });

    test('endsWith finds the row that ends with the suffix', () {
      // Arrange
      notes.notes.insert(const NoteDraft(text: 'head a\u0000b'));

      // Act
      final count = notes.notes.where((o) => o.text.endsWith('a\u0000b')).count();

      // Assert
      expect(count, 1);
    });

    test('containsIgnoringCase does not find a row that lacks the text after the NUL', () {
      // Arrange
      notes.notes.insert(const NoteDraft(text: 'a\u0000b'));

      // Act
      final count = notes.notes.where((o) => o.text.containsIgnoringCase('a\u0000zzz')).count();

      // Assert
      expect(count, 0);
    });

    test('like never matches it, rather than matching the text before the NUL', () {
      // Arrange
      notes.notes.insert(const NoteDraft(text: 'a\u0000b'));
      notes.notes.insert(const NoteDraft(text: 'a'));

      // Act
      final found = texts(notes.notes.where((o) => o.text.like('a')));

      // Assert
      expect(found, ['a']);
    });

    test('like refuses a pattern that holds one', () {
      // Act
      void pattern() => notes.notes.where((o) => o.text.like('a\u0000%'));

      // Assert
      expect(pattern, throwsArgumentError);
    });
  });

  group('isIn of more than 100 values', () {
    for (final text in ['lone \uD800', '\uDC00 lone']) {
      test('finds the text ${text.codeUnits} that isIn of that one value finds', () {
        // Arrange
        final values = [text, for (var index = 0; index < 120; index++) 'note $index'];
        notes.notes.all.insert(values.map((value) => NoteDraft(text: value)).toList()).orThrow();
        final alone = notes.notes.where((o) => o.text.isIn([text])).count();

        // Act
        final many = notes.notes.where((o) => o.text.isIn(values)).count();

        // Assert
        expect(alone, 1);
        expect(many, values.length);
      });
    }

    test('finds the same rows as isIn of each value alone, for seeded texts', () {
      // Arrange
      final random = Random(20261225);
      final stored = <String>{};
      while (stored.length < 300) {
        stored.add(_textOf(random: random, length: 6) + (random.nextInt(10) == 0 ? String.fromCharCode(0xd800) : ''));
      }
      notes.notes.all.insert(stored.map((text) => NoteDraft(text: text)).toList()).orThrow();
      final asked = [
        for (final text in stored)
          if (random.nextBool()) text,
        'absent',
      ];

      // Act
      final many = texts(notes.notes.where((o) => o.text.isIn(asked)));

      // Assert
      final alone = [
        for (final text in asked) ...texts(notes.notes.where((o) => o.text.isIn([text]))),
      ]..sort();
      expect(asked.length, greaterThan(100));
      expect(many, alone);
    });
  });

  test('the text matches agree with Dart for seeded texts', () {
    // Arrange
    final random = Random(162);
    final stored = {for (var index = 0; index < 200; index++) _textOf(random: random, length: 6)}.toList();
    notes.notes.all.insert(stored.map((text) => NoteDraft(text: text)).toList()).orThrow();
    final asked = [for (var index = 0; index < 40; index++) _textOf(random: random, length: 3)];

    // Act
    final found = asked
        .map(
          (text) => [
            texts(notes.notes.where((o) => o.text.startsWith(text))),
            texts(notes.notes.where((o) => o.text.endsWith(text))),
            texts(notes.notes.where((o) => o.text.contains(text))),
            texts(notes.notes.where((o) => o.text.containsIgnoringCase(text))),
          ],
        )
        .toList();

    // Assert
    final expected = asked
        .map(
          (text) => [
            [
              for (final each in stored)
                if (_stored(each).startsWith(_stored(text))) each,
            ]..sort(),
            [
              for (final each in stored)
                if (_stored(each).endsWith(_stored(text))) each,
            ]..sort(),
            [
              for (final each in stored)
                if (_stored(each).contains(_stored(text))) each,
            ]..sort(),
            [
              for (final each in stored)
                if (_asciiLower(each).contains(_asciiLower(text))) each,
            ]..sort(),
          ],
        )
        .toList();
    expect(found, expected);
  });
}
