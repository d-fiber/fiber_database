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
import 'package:fiber_database/src/database/open/encrypted_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as native;

import '../../support/scenario_support.dart';
import '../../support/test_module.dart';

/// A key store over [inner], the database key and the key stored aside
/// alike, whose write or delete number [failingCall] fails, as a Keychain busy
/// for a moment; [refused] fails once, the first time it is stored as the
/// database key.
final class _FailingKeyStore implements DatabaseKeyStore {
  final MemoryKeyStore inner;
  final _FailingKeyStore? _parent;
  int failingCall = 0;
  int _calls = 0;
  DatabaseKey? refused;

  _FailingKeyStore(this.inner) : _parent = null;

  _FailingKeyStore._named({required this.inner, required this._parent});

  _FailingKeyStore get _root => _parent ?? this;

  @override
  Future<DatabaseKey?> read() => inner.read();

  @override
  Future<void> write(DatabaseKey key) async {
    _check();
    if (_parent == null && key == refused) {
      refused = null;
      throw StateError('The keychain refuses the key.');
    }
    await inner.write(key);
  }

  @override
  Future<void> delete() async {
    _check();
    await inner.delete();
  }

  @override
  DatabaseKeyStore named(KeyName name) => _FailingKeyStore._named(inner: inner.named(name), parent: _root);

  void _check() {
    final root = _root;
    root._calls++;
    if (root._calls == root.failingCall) {
      throw StateError('The keychain is busy.');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DatabaseFolder folder;

  setUp(() => folder = DatabaseFolder('key_rotation'));

  tearDown(() {
    Database.reset();
    folder.delete();
  });

  TestModule pages() => TestModule(
    name: 'notes',
    migrations: const [
      DatabaseMigration.sql(['CREATE TABLE notes_pages (text TEXT) STRICT']),
    ],
  );

  Future<DatabaseLease> openWith(DatabaseKeyStore keys) async {
    final lease = await Database.open(module: pages(), database: await folder.open(), keys: keys);
    lease.database.execute("INSERT INTO notes_pages VALUES ('secret')");
    return lease;
  }

  /// The file opened again with the keys of [folder], and whether it had
  /// to be moved aside.
  Future<bool> reopensReadable() async {
    var isRecovered = false;
    final reopened = await openEncryptedDatabase(
      file: folder.file,
      keys: folder.keys,
      retryDelays: const [],
      onRecovery: (_) => isRecovered = true,
    );
    addTearDown(reopened.close);
    return !isRecovered && countRows(database: reopened, table: 'notes_pages') == 1;
  }

  test('two rotations at once run one after the other, and the file reads with the last key', () async {
    // Arrange
    final lease = await openWith(folder.keys);
    final first = DatabaseKey.generate();
    final second = DatabaseKey.generate();

    // Act
    await Future.wait([Database.rotateKey(first), Database.rotateKey(second)]);
    lease.release();

    // Assert
    expect(folder.keys.key, second);
    expect(folder.keys.named(KeyName.nextDatabase).key, isNull);
    expect(await reopensReadable(), isTrue);
  });

  test('two rotations at once, the second one stopped before it stores its key, keep the file readable', () async {
    // Arrange
    final keys = _FailingKeyStore(folder.keys);
    final lease = await openWith(keys);
    final second = DatabaseKey.generate();
    keys.refused = second;

    // Act
    final first = Database.rotateKey(DatabaseKey.generate());
    final stopped = expectLater(Database.rotateKey(second), throwsA(isA<DatabaseKeyUnavailableError>()));
    await first;
    await stopped;
    lease.release();

    // Assert
    expect(await reopensReadable(), isTrue);
  });

  test('a rotation after one that could not store its key keeps that key until it stores it', () async {
    // Arrange
    final keys = _FailingKeyStore(folder.keys);
    final lease = await openWith(keys);
    final unsaved = DatabaseKey.generate();
    keys.refused = unsaved;
    await expectLater(Database.rotateKey(unsaved), throwsA(isA<DatabaseKeyUnavailableError>()));
    final other = native.sqlite3.open(folder.file.path)
      ..execute("PRAGMA cipher = 'chacha20'")
      ..execute('PRAGMA kdf_iter = 1')
      ..execute("PRAGMA hexkey = '${unsaved.hex}'")
      ..select('SELECT count(*) FROM notes_pages');
    addTearDown(other.close);

    // Act
    final busy = Database.rotateKey(DatabaseKey.generate());

    // Assert
    await expectLater(busy, throwsA(isA<DatabaseBusyError>()));
    lease.release();
    other.close();
    expect(folder.keys.key, unsaved);
    expect(await reopensReadable(), isTrue);
  });

  for (var call = 1; call <= 3; call++) {
    test('a rotation whose key store fails at its call $call keeps the file readable', () async {
      // Arrange
      final keys = _FailingKeyStore(folder.keys)..failingCall = call;
      final lease = await openWith(keys);

      // Act
      final rotation = Database.rotateKey(DatabaseKey.generate());

      // Assert
      await expectLater(rotation, throwsA(isA<DatabaseKeyUnavailableError>()));
      lease.release();
      expect(await reopensReadable(), isTrue);
    });
  }
}
