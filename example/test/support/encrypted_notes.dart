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

import 'package:database_example/gen/database/tables.g.dart';
import 'package:fiber_database/fiber_database.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final class EncryptedNotes {
  static const MethodChannel _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  final Directory folder;

  final MemoryKeyStore keys = MemoryKeyStore();

  EncryptedNotes() : folder = Directory.systemTemp.createTempSync('database_example') {
    _messenger.setMockMethodCallHandler(_pathProvider, (call) async => folder.path);
  }

  static TestDefaultBinaryMessenger get _messenger => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  File get file => File('${folder.path}/${Database.fileName}');

  Future<DatabaseExampleTables> initializeTables() async {
    final tables = DatabaseExampleTables();
    await tables.initialize(keys: keys);
    return tables;
  }

  void delete() {
    _messenger.setMockMethodCallHandler(_pathProvider, null);
    folder.deleteSync(recursive: true);
  }
}
