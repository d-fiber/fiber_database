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

/// A reference to a row of the table of [T], loaded only on demand.
///
/// Use it for a model that refers to itself, such as a folder in a
/// folder, or for a loop of models. A field `final Folder parent` would
/// read the parent with every read, without end, so the builder refuses
/// it; `final Ref<Folder>? parent` keeps the key alone. A write whose
/// reference names no row is rejected.
///
/// The generated code adds a `ref` getter to each model, and a typed `id`
/// and a `get` to each `Ref` of it, which reads the row from the tables:
///
/// ```dart
/// final child = db.folders.insert(FolderDraft(name: 'b', parent: root.ref)).orThrow();
/// final parent = child.parent!.get(db);           // Folder?
/// final same = db.folders.key(child.parent!.id).get();
/// ```
@immutable
final class Ref<T extends Object> {
  /// The key of the row, of the type of the key of [T].
  final Object key;

  /// The reference to the row of [T] whose key is [key].
  ///
  /// The generated `ref` getter of a model builds it with the right key;
  /// a key of another type fails the write that holds it.
  const Ref(this.key);

  @override
  bool operator ==(Object other) => other is Ref<T> && other.key == key;

  @override
  int get hashCode => Object.hash(T, key);

  @override
  String toString() => 'Ref<$T>($key)';
}
