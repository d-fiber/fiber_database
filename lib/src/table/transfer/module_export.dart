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

import 'package:fiber_database/src/table/transfer/table_export.dart';
import 'package:meta/meta.dart';

/// Every table of a module, as a backup keeps them, with the version of
/// the module they were read at: what `exportJson` of the generated tables
/// returns.
///
/// ```dart
/// final text = db.exportJson().encode();
/// // later, after a reinstall
/// db.importJson(ModuleExport.fromJson(jsonDecode(text) as Map<String, Object?>));
/// ```
///
/// The JSON carries [currentFormat], so that a later version of this
/// package still reads a backup written today.
@immutable
final class ModuleExport {
  /// The format of the JSON this class writes and reads.
  static const int currentFormat = 1;

  /// The name of the module.
  final String module;

  /// The version of the module the rows were read at.
  final int version;

  /// Its tables.
  final List<TableExport> tables;

  /// The tables [tables] of the module [module] at [version].
  const ModuleExport({required this.module, required this.version, required this.tables});

  /// The module read back from [json].
  ///
  /// Throws a [FormatException] when [json] is not a module this class
  /// wrote, or of a format it does not read.
  factory ModuleExport.fromJson(Map<String, Object?> json) {
    final format = json['format'];
    if (format != currentFormat) {
      throw FormatException(
        'The backup is of the format $format, and this version reads the '
        'format $currentFormat.',
      );
    }
    final module = json['module'];
    final version = json['version'];
    final tables = json['tables'];
    if (module is! String || version is! int || tables is! List<Object?>) {
      throw const FormatException('A module needs its module, version and tables.');
    }
    return ModuleExport(module: module, version: version, tables: [for (final table in tables) _table(table)]);
  }

  static TableExport _table(Object? value) => switch (value) {
    final Map<String, Object?> json => TableExport.fromJson(json),
    _ => throw const FormatException('A table is not an object.'),
  };

  /// This module as JSON.
  Map<String, Object?> toJson() => {
    'format': currentFormat,
    'module': module,
    'version': version,
    'tables': [for (final table in tables) table.toJson()],
  };

  /// This module as a JSON text.
  String encode() => jsonEncode(toJson());
}
