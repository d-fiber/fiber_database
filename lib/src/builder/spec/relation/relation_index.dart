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

import 'package:fiber_database/src/builder/code/names.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/model_spec.dart';
import 'package:fiber_database/src/builder/spec/package_spec.dart';
import 'package:fiber_database/src/builder/spec/relation/link_spec.dart';
import 'package:fiber_database/src/builder/spec/relation/reverse_spec.dart';

/// The reverse relations of [target], each named after the table of its
/// source, or after its table and its field when the source refers to it
/// through several fields or is [target] itself.
List<ReverseSpec> reversesOf({required PackageSpec package, required ModelSpec target}) {
  final found = <ReverseSpec>[];
  for (final source in package.models) {
    final fields = [
      for (final field in source.fields)
        if (field is KeyHolderField && field.target == target.className) field,
    ];
    for (final field in fields) {
      final isPlain = fields.length == 1 && source != target;
      found.add(
        ReverseSpec(
          source: source,
          field: field,
          name: isPlain ? source.getterName : '${source.getterName}As${upperFirst(field.name)}',
        ),
      );
    }
  }
  return found;
}

/// The link models whose rows link [near] to another model: models with
/// exactly two related rows, never null, of two different models.
List<LinkSpec> linksOf({required PackageSpec package, required ModelSpec near}) {
  final found = <LinkSpec>[];
  for (final link in package.models) {
    final relations = link.relations;
    if (relations.length != 2 ||
        relations.any((relation) => relation.isNullable) ||
        relations.first.target == relations.last.target) {
      continue;
    }
    for (var index = 0; index < 2; index++) {
      final side = relations[index];
      final other = relations[1 - index];
      if (side.target == near.className) {
        found.add(LinkSpec(link: link, near: side, far: other, name: pluralOf(other.name)));
      }
    }
  }
  return found;
}
