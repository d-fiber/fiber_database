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

/// The lists of related rows a read loaded, which the generated code takes
/// the list of each model from.
final class Loaded {
  /// Nothing loaded, for a read without list.
  @internal
  static final Loaded none = Loaded(groups: const {});
  final Map<Object, Object> _groups;
  final Map<Object, Map<Object, Object>>? _decoded;

  /// The lists of a read, by the list they belong to, and the models
  /// already built by the read, [_decoded], shared with the reads of its
  /// lists.
  @internal
  Loaded({required this._groups, this._decoded});

  /// The models of [shape] already built by this read, by their key, or
  /// `null` when this read keeps none.
  @internal
  Map<Object, Object>? decodedOf(Object shape) => _decoded == null ? null : _decoded[shape] ??= {};

  /// The groups loaded for [list], by the key of their owner, or `null`
  /// when the read skipped it.
  @internal
  Object? groupsOf(Object list) => _groups[list];
}
