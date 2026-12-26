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

import 'package:fiber_database_devtools/src/model/table_info.dart';
import 'package:flutter/foundation.dart';

/// One module of the database of the app: its name, its version and its
/// tables.
@immutable
final class ModuleInfo {
  /// The name of the module.
  final String name;

  /// The version its migrations reached.
  final int version;

  /// Its tables.
  final List<TableInfo> tables;

  /// The module [name] at [version], whose tables are [tables].
  const ModuleInfo({required this.name, required this.version, required this.tables});

  /// The module read from [json].
  factory ModuleInfo.fromJson(Map<String, Object?> json) => ModuleInfo(
    name: json['name']! as String,
    version: json['version']! as int,
    tables: (json['tables']! as List<Object?>)
        .map((table) => TableInfo.fromJson(table! as Map<String, Object?>))
        .toList(),
  );

  /// Every module of [json], the answer of `ext.database.modules`, or
  /// none while the database is closed.
  static List<ModuleInfo> listOf(Map<String, Object?> json) => [
    if (json['open'] == true)
      for (final module in json['modules']! as List<Object?>) ModuleInfo.fromJson(module! as Map<String, Object?>),
  ];
}
