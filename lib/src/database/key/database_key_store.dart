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
import 'package:fiber_database/src/database/key/key_name.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the database key is stored, outside the database.
///
/// The app uses [DatabaseKeyStore.secure], the secure storage of the
/// system. A test gives a `MemoryKeyStore` to `Database.initialize(keys:)`.
/// A package that needs a key of its own stores it next to the database key
/// with [named].
///
/// ```dart
/// const valueKey = KeyName('preferences.value_key');
/// final store = const DatabaseKeyStore.secure().named(valueKey);
/// final key = await store.get() ?? DatabaseKey.generate();
/// await store.save(key);
/// ```
abstract interface class DatabaseKeyStore {
  /// The secure storage of the system.
  ///
  /// The key never leaves the device and is not part of a backup, so a
  /// copy of the database is useless on another device.
  ///
  /// On Android, a failure of the Keystore is reported as an error rather
  /// than answered by wiping the stored keys, as the plugin would do by
  /// default: a Keystore that fails for a moment after a boot or an update
  /// must not cost the user their data. The database reads the key again
  /// a few times before it gives up, and a later open tries again.
  const factory DatabaseKeyStore.secure() = _SecureKeyStore;

  /// The stored key, `null` when there is none or it was lost.
  Future<DatabaseKey?> get();

  /// Stores [key] in place of the current one.
  Future<void> save(DatabaseKey key);

  /// Forgets the stored key.
  Future<void> delete();

  /// The store of the key named [name], in the same place as this one.
  DatabaseKeyStore named(KeyName name);
}

final class _SecureKeyStore implements DatabaseKeyStore {
  final KeyName _name;
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
    mOptions: MacOsOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
      usesDataProtectionKeychain: false,
    ),
  );

  const _SecureKeyStore([this._name = KeyName.database]);

  @override
  Future<DatabaseKey?> get() async => DatabaseKey.tryParse(await _storage.read(key: _name.value));

  @override
  Future<void> save(DatabaseKey key) => _storage.write(key: _name.value, value: key.hex);

  @override
  Future<void> delete() => _storage.delete(key: _name.value);

  @override
  DatabaseKeyStore named(KeyName name) => _SecureKeyStore(name);
}
