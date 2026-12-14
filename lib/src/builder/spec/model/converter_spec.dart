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

import 'package:meta/meta.dart';

/// The converter of a `@Convert` field: a class with a const constructor
/// that takes no argument, which the generated code calls.
@immutable
final class ConverterSpec {
  /// The name of the class.
  final String className;

  /// The library that declares it.
  final String libraryUri;

  /// The type arguments of a generic converter, as Dart writes them, such
  /// as `Tag` for `EnumListConverter<Tag>`, or empty.
  final List<String> typeArguments;

  /// The converter [className], declared in [libraryUri].
  const ConverterSpec({required this.className, required this.libraryUri, this.typeArguments = const []});

  /// Whether `database` declares it, so that the generated file names
  /// it through the prefix of that package rather than importing it.
  bool get isBuiltIn => libraryUri.startsWith('package:fiber_database/');

  /// The Dart that builds the converter.
  String get code {
    final arguments = typeArguments.isEmpty ? '' : '<${typeArguments.join(', ')}>';
    return 'const ${isBuiltIn ? 'db.' : ''}$className$arguments()';
  }
}
