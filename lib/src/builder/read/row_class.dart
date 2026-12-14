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

import 'package:analyzer/dart/element/element.dart';
import 'package:source_gen/source_gen.dart';

/// Stops the build when [element], whose name is [className], cannot be
/// read as a row: [what] names the annotation in the message.
///
/// A row is built back from its columns by the generated code, so its
/// class is public, final and not generic.
void checkRowClass({required ClassElement element, required String className, required String what}) {
  final problem = switch (element) {
    _ when className.startsWith('_') => 'is private',
    _ when element.typeParameters.isNotEmpty => 'is generic, and a table cannot know its type arguments',
    _ when element.isAbstract => 'is abstract, so a row read back could not be built',
    _ when !element.isFinal =>
      'is not final, so a subclass could add '
          'fields the table does not hold',
    _ => null,
  };
  if (problem != null) {
    throw InvalidGenerationSourceError(
      '$what goes on a public, final, non-generic class whose fields are '
      'final: $className $problem.',
      element: element,
    );
  }
}

/// The public unnamed constructor of [element], whose name is
/// [className], which the generated code builds each row read back with.
ConstructorElement rowConstructorOf({required ClassElement element, required String className}) {
  final constructor = element.unnamedConstructor;
  if (constructor == null || constructor.isPrivate) {
    throw InvalidGenerationSourceError(
      '$className needs a public unnamed constructor taking each field as '
      'a named parameter: the table builds each row read back with it.',
      element: element,
    );
  }
  return constructor;
}
