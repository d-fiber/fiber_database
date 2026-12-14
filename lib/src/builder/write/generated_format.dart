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

import 'package:build/build.dart';
import 'package:dart_style/dart_style.dart';
import 'package:pub_semver/pub_semver.dart';

/// Formats [code] the way `dart format` formats a file of a package whose
/// language version is [languageVersion], at 120 columns.
///
/// The style of `dart format` follows the language version of the package,
/// not the newest one the formatter knows. A file formatted with a newer
/// version than the package's own can differ on long lines, and then
/// `dart format --set-exit-if-changed` fails on a file nobody wrote by hand.
///
/// ```dart
/// final code = formatGenerated(
///   code: source,
///   languageVersion: Version(3, 11, 0),
/// );
/// ```
String formatGenerated({required String code, required Version languageVersion}) =>
    DartFormatter(languageVersion: languageVersion, pageWidth: 120).format(code);

/// The language version of the package [buildStep] builds, from its
/// package config, or the newest one the formatter knows when the config
/// does not give it.
///
/// ```dart
/// final version = await languageVersionOf(buildStep); // 3.11.0
/// ```
Future<Version> languageVersionOf(BuildStep buildStep) async {
  final config = await buildStep.packageConfig;
  final language = config[buildStep.inputId.package]?.languageVersion;
  if (language == null) return DartFormatter.latestLanguageVersion;
  return Version(language.major, language.minor, 0);
}
