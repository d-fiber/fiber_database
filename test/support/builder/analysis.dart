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
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:path/path.dart' as p;

/// The packages `database` resolves, from its package config, with
/// absolute roots, read from the folder of the package.
List<Map<String, Object?>> databasePackages() {
  final source = File('.dart_tool/package_config.json');
  final json = jsonDecode(source.readAsStringSync()) as Map<String, Object?>;
  return (json['packages']! as List<Object?>)
      .map((package) => _absolute(package: package! as Map<String, Object?>, config: source.absolute.uri))
      .toList();
}

Map<String, Object?> _absolute({required Map<String, Object?> package, required Uri config}) => {
  ...package,
  'rootUri': '${config.resolve('${package['rootUri']}')}',
};

/// An analysis context of the package at [root], with the Dart SDK of the
/// Flutter that [packages] point to.
AnalysisContext analysisContextOf({required String root, required List<Map<String, Object?>> packages}) {
  final flutter = packages.firstWhere((package) => package['name'] == 'flutter');
  final sdk = p.join(p.fromUri(Uri.parse('${flutter['rootUri']}')), '..', '..', 'bin', 'cache', 'dart-sdk');
  final collection = AnalysisContextCollection(includedPaths: [root], sdkPath: p.normalize(sdk));
  return collection.contextFor(root);
}

/// The compile errors of the file at [path] in [context].
Future<List<String>> compileErrorsOf({required AnalysisContext context, required String path}) async {
  final result = await context.currentSession.getErrors(path);
  if (result is! ErrorsResult) return ['$path: $result'];
  return [
    for (final diagnostic in result.diagnostics)
      if (diagnostic.severity == Severity.error) '${p.basename(path)}:${diagnostic.offset}: ${diagnostic.message}',
  ];
}
