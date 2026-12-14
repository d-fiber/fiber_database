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

import 'package:fiber_database/src/annotation/key/key_generation.dart';
import 'package:meta/meta_meta.dart';

/// Marks the primary key of a `@Table` model, and says who gives it.
///
/// Without it, the field `id` is the key: an `int` id is given by the
/// database, a `String` id by the app. Use it when the key has another
/// name, or to choose how new keys are made. The key is an `int`, a
/// `String`, or an extension type over one of them, never nullable.
///
/// When the table gives the key ([PrimaryKey.autoIncrement],
/// [PrimaryKey.rowId], [PrimaryKey.uuid], [PrimaryKey.ulid]), `insert`
/// takes a generated draft without the key and returns the row with it.
///
/// ```dart
/// @PrimaryKey.uuid()
/// final String id;
/// ```
@Target({TargetKind.field})
final class PrimaryKey {
  /// Who gives the key of each new row.
  final KeyGeneration generation;

  /// A key the app gives to each row.
  const PrimaryKey() : generation = KeyGeneration.app;

  /// An `int` key given by the database, never reused.
  const PrimaryKey.autoIncrement() : generation = KeyGeneration.autoIncrement;

  /// An `int` key given by the database, which may reuse the key of the
  /// last deleted row: the cheapest insert, for rows written often such as
  /// log entries.
  const PrimaryKey.rowId() : generation = KeyGeneration.rowId;

  /// A random UUID version 4 such as
  /// `0b6f4c3e-8a1d-4f53-9c2e-6d1f0a7b3e95`.
  const PrimaryKey.uuid() : generation = KeyGeneration.uuid;

  /// A ULID of 26 characters such as `01JDZ3M8Q4V6X2K7T9B5N1C0RH`: random,
  /// and sorted by creation time.
  const PrimaryKey.ulid() : generation = KeyGeneration.ulid;
}
