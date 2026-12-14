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

import 'package:devtools_app_shared/service.dart';
import 'package:fiber_database_devtools/src/model/logged_statement.dart';
import 'package:fiber_database_devtools/src/model/module_info.dart';
import 'package:fiber_database_devtools/src/model/rows_page.dart';

/// Calls a service extension of the app with its parameters, and answers
/// its JSON.
typedef ExtensionCall = Future<Map<String, Object?>> Function(String method, Map<String, String> parameters);

/// The service extensions `ext.database.*` of the inspected app.
final class InspectorService {
  final ExtensionCall _call;

  /// The prefix of the names of the service extensions.
  static const String prefix = 'ext.database';

  /// How many rows a page holds.
  static const int pageSize = 50;

  /// The service that reaches the app through `call`.
  const InspectorService(this._call);

  /// The service that reaches the app through the VM service of
  /// [manager].
  factory InspectorService.of(ServiceManager manager) => InspectorService((method, parameters) async {
    final response = await manager.callServiceExtensionOnMainIsolate(method, args: parameters);
    final json = response.json ?? const <String, Object?>{};
    return switch (json['result']) {
      final String text => jsonDecode(text) as Map<String, Object?>,
      _ => json,
    };
  });

  /// The modules of the database, none while it is closed.
  Future<List<ModuleInfo>> modules() async => ModuleInfo.listOf(await _call('$prefix.modules', const {}));

  /// The page of the rows of [table] from [offset], [limit] at most.
  Future<RowsPage> rows({required String table, required int offset, int limit = 50}) async =>
      RowsPage.fromJson(await _call('$prefix.rows', {'table': table, 'offset': '$offset', 'limit': '$limit'}));

  /// The last statements, the newest first, the log turned on when
  /// [isEnabled] says so and emptied when [isClearing].
  Future<List<LoggedStatement>> statements({bool? isEnabled, bool isClearing = false}) async => LoggedStatement.listOf(
    await _call('$prefix.queries', {if (isEnabled != null) 'enable': '$isEnabled', if (isClearing) 'clear': 'true'}),
  );
}
