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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scenario_support.dart';
import '../../support/tables/notes/database.tables.g.dart';
import '../../support/tables/notes/sample.dart';
import '../../support/tables/notes_bed.dart';
import '../../support/tables/values/note_id.dart';
import '../../support/tables/values/priority.dart';
import '../../support/tables/values/title.dart';

Sample _sample({
  String id = 'a',
  int integer = 1,
  double real = 1.5,
  bool isOn = true,
  String text = 'text',
  DateTime? moment,
  Duration span = const Duration(seconds: 3),
  Uint8List? bytes,
  Priority priority = Priority.high,
  Title title = const Title('title'),
  int? maybeInteger,
  double? maybeReal,
  bool? isMaybeOn,
  String? maybeText,
  DateTime? maybeMoment,
  Duration? maybeSpan,
  Uint8List? maybeBytes,
  Priority? maybePriority,
  NoteId? maybeNote,
}) => Sample(
  id: id,
  integer: integer,
  real: real,
  flag: isOn,
  text: text,
  moment: moment ?? DateTime.utc(2026, 11, 29, 10, 30, 0, 0, 123),
  span: span,
  bytes: bytes ?? Uint8List.fromList([1, 2, 3]),
  priority: priority,
  title: title,
  maybeInteger: maybeInteger,
  maybeReal: maybeReal,
  maybeFlag: isMaybeOn,
  maybeText: maybeText,
  maybeMoment: maybeMoment,
  maybeSpan: maybeSpan,
  maybeBytes: maybeBytes,
  maybePriority: maybePriority,
  maybeNote: maybeNote,
);

void _expectSame({required Sample actual, required Sample expected}) {
  expect(actual.id, expected.id);
  expect(actual.integer, expected.integer);
  expect(actual.real, expected.real);
  expect(actual.flag, expected.flag);
  expect(actual.text, expected.text);
  expect(actual.moment, expected.moment.toUtc());
  expect(actual.moment.isUtc, isTrue);
  expect(actual.span, expected.span);
  expect(actual.bytes, expected.bytes);
  expect(actual.priority, expected.priority);
  expect(actual.title, expected.title);
  expect(actual.maybeInteger, expected.maybeInteger);
  expect(actual.maybeReal, expected.maybeReal);
  expect(actual.maybeFlag, expected.maybeFlag);
  expect(actual.maybeText, expected.maybeText);
  expect(actual.maybeMoment, expected.maybeMoment?.toUtc());
  expect(actual.maybeSpan, expected.maybeSpan);
  expect(actual.maybeBytes, expected.maybeBytes);
  expect(actual.maybePriority, expected.maybePriority);
  expect(actual.maybeNote, expected.maybeNote);
}

void main() {
  late LeaseTracker leases;
  late NotesTables notes;

  setUp(() async {
    leases = LeaseTracker();
    notes = await initializeNotes(leases: leases);
  });

  tearDown(() => leases.release());

  test('every type reads back as written', () {
    // Arrange
    final sample = _sample(
      maybeInteger: -7,
      maybeReal: -0.25,
      isMaybeOn: false,
      maybeText: 'maybe',
      maybeMoment: DateTime.utc(1969, 7, 20, 20, 17),
      maybeSpan: const Duration(microseconds: -1),
      maybeBytes: Uint8List(0),
      maybePriority: Priority.low,
      maybeNote: const NoteId(42),
    );

    // Act
    final written = notes.samples.insert(sample).orThrow();
    final read = notes.samples.key('a').get();

    // Assert
    _expectSame(actual: written, expected: sample);
    _expectSame(actual: read!, expected: sample);
  });

  test('every nullable field reads back null', () {
    // Arrange
    final sample = _sample();

    // Act
    notes.samples.insert(sample);
    final read = notes.samples.key('a').get()!;

    // Assert
    _expectSame(actual: read, expected: sample);
    expect(read.maybeBytes, isNull);
    expect(read.maybeNote, isNull);
  });

  test('the limits of each type read back as written', () {
    // Arrange
    final sample = _sample(
      integer: -9223372036854775808,
      maybeInteger: 9223372036854775807,
      real: double.infinity,
      maybeReal: -double.minPositive,
      text: '',
      maybeText: 'nul \u0000 inside, accents é, emoji 🧪',
      moment: DateTime.utc(-271821, 4, 20),
      maybeMoment: DateTime.utc(275760, 9, 13),
      span: Duration.zero,
      bytes: Uint8List.fromList(List.generate(256, (index) => index)),
    );

    // Act
    notes.samples.insert(sample);

    // Assert
    _expectSame(actual: notes.samples.key('a').get()!, expected: sample);
  });

  test('a local date comes back as the same instant in UTC', () {
    // Arrange
    final local = DateTime(2026, 3, 29, 2, 30);

    // Act
    notes.samples.insert(_sample(moment: local));
    final read = notes.samples.key('a').get()!.moment;

    // Assert
    expect(read.isUtc, isTrue);
    expect(read.isAtSameMomentAs(local), isTrue);
  });

  test('the dates are stored as microseconds and the enums by name', () {
    // Arrange
    final moment = DateTime.utc(2026, 1, 2, 3, 4, 5, 6, 7);

    // Act
    notes.samples.insert(_sample(moment: moment, priority: Priority.low));
    final row = notes.database.select('SELECT moment, priority, flag, span FROM notes_samples').single;

    // Assert
    expect(row['moment'], moment.microsecondsSinceEpoch);
    expect(row['priority'], 'low');
    expect(row['flag'], 1);
    expect(row['span'], 3000000);
  });

  test('an update writes every type back', () {
    // Arrange
    notes.samples.insert(_sample());
    final changed = _sample(
      integer: 2,
      isOn: false,
      priority: Priority.normal,
      maybeText: 'now set',
      maybeNote: const NoteId(1),
    );

    // Act
    final result = notes.samples.update(changed);

    // Assert
    expect(result.orThrow(), 1);
    _expectSame(actual: notes.samples.key('a').get()!, expected: changed);
  });

  test('a NaN in a required double is rejected as a null', () {
    // Arrange
    final sample = _sample(real: double.nan);

    // Act
    final result = notes.samples.insert(sample);

    // Assert
    expect(result, isA<Rejected<Sample>>().having((rejected) => rejected.conflict, 'conflict', WriteConflict.notNull));
  });

  test('an enum value missing from the enum throws when it is read', () {
    // Arrange
    notes.samples.insert(_sample());
    notes.database.execute("UPDATE notes_samples SET priority = 'urgent'");

    // Act
    Sample? read() => notes.samples.key('a').get();

    // Assert
    expect(
      read,
      throwsA(
        isA<DatabaseUnknownValueError>().having((error) => error.value, 'value', 'urgent').having(
          (error) => error.choices,
          'choices',
          ['low', 'normal', 'high'],
        ),
      ),
    );
  });
}
