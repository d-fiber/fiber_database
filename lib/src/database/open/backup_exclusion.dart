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

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:meta/meta.dart';

/// Sets whether the files of [paths] are left out of the iCloud and
/// computer backups of iOS and macOS, through the `isExcludedFromBackup`
/// property of their URL. Returns the paths it could not mark; a path that
/// does not exist is passed over. Does nothing on another system.
@internal
List<String> markExcludedFromBackup({required List<String> paths, required bool isExcluded}) {
  if (!Platform.isIOS && !Platform.isMacOS) return const [];
  final failed = <String>[];
  final foundation = _Foundation.load();
  for (final path in paths) {
    if (!File(path).existsSync() && !Directory(path).existsSync()) continue;
    if (!foundation.setExcluded(path: path, isExcluded: isExcluded)) {
      failed.add(path);
    }
  }
  return failed;
}

/// Whether the file [path] is left out of the backups, `null` on a system
/// without the property or when it cannot be read.
@visibleForTesting
bool? isExcludedFromBackup(String path) {
  if (!Platform.isIOS && !Platform.isMacOS) return null;
  return _Foundation.load().isExcluded(path);
}

typedef _CreateUrl = Pointer<Void> Function(Pointer<Void>, Pointer<Uint8>, int, int);
typedef _Set = int Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>);
typedef _Copy = int Function(Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>, Pointer<Pointer<Void>>);
typedef _ReleaseNative = Void Function(Pointer<Void>);
typedef _Release = void Function(Pointer<Void>);
typedef _Malloc = Pointer<Void> Function(int);

/// The functions of CoreFoundation that read and write the backup
/// property of a file, called directly so that the package needs no code
/// of its own on iOS and macOS.
final class _Foundation {
  static _Foundation? _loaded;
  final _CreateUrl _createUrl;
  final _Set _set;
  final _Copy _copy;
  final _Release _release;
  final _Malloc _malloc;
  final _Release _free;
  final Pointer<Void> _key;
  final Pointer<Void> _true;
  final Pointer<Void> _false;

  _Foundation._({
    required this._createUrl,
    required this._set,
    required this._copy,
    required this._release,
    required this._malloc,
    required this._free,
    required this._key,
    required Pointer<Void> yes,
    required Pointer<Void> no,
  }) : _true = yes,
       _false = no;

  factory _Foundation.load() => _loaded ??= _Foundation._open();

  factory _Foundation._open() {
    final library = DynamicLibrary.open('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation');
    final process = DynamicLibrary.process();
    Pointer<Void> constant(String name) => library.lookup<Pointer<Void>>(name).value;
    return _Foundation._(
      createUrl: library
          .lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Uint8>, IntPtr, Uint8), _CreateUrl>(
            'CFURLCreateFromFileSystemRepresentation',
          ),
      set: library
          .lookupFunction<Uint8 Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>), _Set>(
            'CFURLSetResourcePropertyForKey',
          ),
      copy: library
          .lookupFunction<
            Uint8 Function(Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>, Pointer<Pointer<Void>>),
            _Copy
          >('CFURLCopyResourcePropertyForKey'),
      release: library.lookupFunction<_ReleaseNative, _Release>('CFRelease'),
      malloc: process.lookupFunction<Pointer<Void> Function(IntPtr), _Malloc>('malloc'),
      free: process.lookupFunction<_ReleaseNative, _Release>('free'),
      key: constant('kCFURLIsExcludedFromBackupKey'),
      yes: constant('kCFBooleanTrue'),
      no: constant('kCFBooleanFalse'),
    );
  }

  bool setExcluded({required String path, required bool isExcluded}) {
    final url = _url(path);
    if (url == nullptr) return false;
    try {
      return _set(url, _key, isExcluded ? _true : _false, nullptr) != 0;
    } finally {
      _release(url);
    }
  }

  bool? isExcluded(String path) {
    final url = _url(path);
    if (url == nullptr) return null;
    final value = _malloc(sizeOf<Pointer<Void>>()).cast<Pointer<Void>>();
    try {
      value.value = nullptr;
      if (_copy(url, _key, value, nullptr) == 0) return null;
      final read = value.value;
      if (read == nullptr) return null;
      final isExcluded = read == _true;
      _release(read);
      return isExcluded;
    } finally {
      _free(value.cast());
      _release(url);
    }
  }

  Pointer<Void> _url(String path) {
    final encoded = utf8.encode(File(path).absolute.path);
    final buffer = _malloc(encoded.length).cast<Uint8>();
    try {
      buffer.asTypedList(encoded.length).setAll(0, encoded);
      return _createUrl(nullptr, buffer, encoded.length, Directory(path).existsSync() ? 1 : 0);
    } finally {
      _free(buffer.cast());
    }
  }
}
