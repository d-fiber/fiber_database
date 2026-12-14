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

import 'package:fiber_database/src/database/key/database_key.dart';
import 'package:fiber_database/src/database/key/database_key_store.dart';
import 'package:fiber_database/src/database/key/key_name.dart';
import 'package:meta/meta.dart';

/// A key store in memory, for tests.
///
/// Use it to test what happens when the key is lost or the device refuses
/// it:
///
/// ```dart
/// final keys = MemoryKeyStore();
/// await Database.initialize(keys: keys);
/// keys.key = null; // the key is lost
/// keys.refuses = true; // the device refuses every read and write
/// keys.failingReads = 2; // the next two reads fail, as a Keystore may
/// ```
@visibleForTesting
final class MemoryKeyStore implements DatabaseKeyStore {
  /// The key kept, `null` when there is none.
  DatabaseKey? key;

  /// Whether every read and write throws, as on a device without a
  /// keyring.
  bool isRefusing = false;

  /// How many of the next reads throw before the store answers again, as
  /// a key store that fails for a moment after a boot.
  int failingReads = 0;

  /// How many reads were made, failed ones included.
  int reads = 0;
  final Map<KeyName, MemoryKeyStore> _named = {};

  /// A store that keeps no key yet.
  MemoryKeyStore();

  @override
  Future<DatabaseKey?> read() async {
    reads++;
    _checkAccess();
    if (failingReads > 0) {
      failingReads--;
      throw StateError('The key store is not ready.');
    }
    return key;
  }

  @override
  Future<void> write(DatabaseKey key) async {
    _checkAccess();
    this.key = key;
  }

  @override
  Future<void> delete() async {
    _checkAccess();
    key = null;
  }

  /// The store of the key named [name], the same one at each call.
  @override
  MemoryKeyStore named(KeyName name) => _named.putIfAbsent(name, MemoryKeyStore.new);

  void _checkAccess() {
    if (isRefusing) {
      throw StateError('No keyring.');
    }
  }
}
