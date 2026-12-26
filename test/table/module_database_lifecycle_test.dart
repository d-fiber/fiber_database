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
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import '../support/tables/notes/database.tables.g.dart';

void main() {
  tearDown(Database.reset);

  test('built tables read nothing and throw the typed error until initialize completes', () async {
    // Arrange
    final tables = NotesTables();

    // Act
    void read() => tables.notes.all.count();

    // Assert
    expect(tables.isInitialized.value, isFalse);
    expect(
      read,
      throwsA(
        isA<NotInitializedError>().having(
          (error) => error.message,
          'message',
          'NotesTables is not initialized: await initialize() first.',
        ),
      ),
    );
    expect(() => tables.lease, throwsA(isA<NotInitializedError>()));
    expect(Database.isInitialized.value, isFalse);
  });

  test('initialize sets the tables up once, the arguments of a second call ignored', () async {
    // Arrange
    final tables = NotesTables();
    final seen = <bool>[];
    final subscription = tables.isInitialized.stream.listen(seen.add);

    // Act
    await Future.wait([tables.initialize(isInMemory: true), tables.initialize(isInMemory: true)]);
    await tables.initialize(database: sqlite3.openInMemory());
    tables.notes.insert(const NoteDraft(text: 'milk'));
    await pumpEventQueue();
    await subscription.cancel();

    // Assert
    expect(tables.isInitialized.value, isTrue);
    expect(Database.leaseCount, 1);
    expect(tables.notes.all.count(), 1);
    expect(seen.last, isTrue);
  });

  test('dispose releases the lease, and initialize after it sets the tables up again', () async {
    // Arrange
    final tables = NotesTables();
    await tables.initialize(isInMemory: true);

    // Act
    await tables.dispose();
    final isDisposed = !tables.isInitialized.value;
    await tables.initialize(isInMemory: true);

    // Assert
    expect(isDisposed, isTrue);
    expect(tables.isInitialized.value, isTrue);
    expect(tables.notes.all.count(), 0);
    expect(Database.leaseCount, 1);
  });

  test('dispose before initialize, or twice, does nothing', () async {
    // Arrange
    final tables = NotesTables();

    // Act
    await tables.dispose();
    await tables.initialize(isInMemory: true);
    await tables.dispose();
    await tables.dispose();

    // Assert
    expect(tables.isInitialized.value, isFalse);
    expect(Database.leaseCount, 0);
  });

  test('the tables of two packages are set up and disposed on their own', () async {
    // Arrange
    final first = NotesTables();
    final second = NotesTables();
    await first.initialize(isInMemory: true);
    await second.initialize(isInMemory: true);

    // Act
    await first.dispose();

    // Assert
    expect(() => first.notes.all.count(), throwsA(isA<NotInitializedError>()));
    expect(second.notes.all.count(), 0);
    expect(Database.isInitialized.value, isTrue);
  });

  test('a released lease and an absent database throw the typed error', () async {
    // Arrange
    final tables = NotesTables();
    await tables.initialize(isInMemory: true);
    final lease = tables.lease;

    // Act
    await tables.dispose();

    // Assert
    expect(
      () => lease.database,
      throwsA(
        isA<NotInitializedError>().having(
          (error) => error.message,
          'message',
          'DatabaseLease is not initialized: the lease was released; take a new one with Database.open(module:).',
        ),
      ),
    );
    expect(
      () => Database.lease(NotesTables.module),
      throwsA(isA<NotInitializedError>().having((error) => error.name, 'name', 'Database')),
    );
  });
}
