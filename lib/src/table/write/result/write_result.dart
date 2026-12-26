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

import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/write/result/field_name.dart';
import 'package:fiber_database/src/table/write/result/violation.dart';
import 'package:fiber_database/src/table/write/result/write_conflict.dart';

/// What a write returns: [Written] with its value, or [Rejected] with the
/// rule of the table it would break.
///
/// A broken rule, such as an email already taken in a `@Unique` column, is
/// something the app expects and shows to the user, so it is a result to
/// handle rather than an exception. Any other failure is still thrown.
///
/// ```dart
/// switch (users.insert(UserDraft(email: email))) {
///   case Written(:final value):
///     show(value);
///   case Rejected(conflict: WriteConflict.unique, :final fields)
///       when fields.contains(const FieldName('email')):
///     showEmailTaken();
///   case Rejected():
///     showError();
/// }
/// ```
sealed class WriteResult<T> {
  const WriteResult();

  /// Whether the write went through.
  bool get isWritten => this is Written<T>;

  /// The value of a written result, or `null` for a rejected one.
  T? get valueOrNull;

  /// The value of a written result.
  ///
  /// Use it for a write that no rule can refuse. Throws a
  /// [DatabaseWriteRejectedError] for a rejected one.
  T orThrow();

  /// This result with [convert] applied to its value when it was written.
  WriteResult<R> map<R>(R Function(T value) convert);
}

/// A write that went through, returning [value].
final class Written<T> extends WriteResult<T> {
  /// What the write returned: the row as stored, or how many rows changed.
  final T value;

  /// The result of a write that returned [value].
  const Written(this.value);

  @override
  T get valueOrNull => value;

  @override
  T orThrow() => value;

  @override
  Written<R> map<R>(R Function(T value) convert) => Written(convert(value));
}

/// A write that the table refused, because it would break [conflict] on
/// the table [table]; nothing of it was kept.
final class Rejected<T> extends WriteResult<T> {
  /// The table written to.
  final String table;

  /// The rule the write would break.
  final WriteConflict conflict;

  /// The field and the rule it breaks, for [WriteConflict.invalid], else
  /// `null`.
  final Violation? violation;
  final List<FieldName> _fields;

  /// The result of a write on [table] refused for [conflict], and for
  /// [WriteConflict.invalid] the [violation] of a rule of a field.
  /// [_fields] are the fields that caused it, when known.
  const Rejected({required this.table, required this.conflict, this.violation, this._fields = const []});

  /// The fields of the model that caused the refusal, so that a form can
  /// point at the right input: the fields of the `@Unique` value already
  /// taken, of a key already stored, of a required value missing, or the
  /// field of a [violation]. Empty when the table cannot tell, such as for
  /// [WriteConflict.stale] or [WriteConflict.missing].
  ///
  /// ```dart
  /// if (result case Rejected(:final fields)
  ///     when fields.contains(const FieldName('email'))) {
  ///   emailError = 'This email is already taken';
  /// }
  /// ```
  List<FieldName> get fields => _fields.isNotEmpty ? _fields : [?violation?.field];

  @override
  T? get valueOrNull => null;

  @override
  T orThrow() =>
      throw DatabaseWriteRejectedError(table: table, conflict: conflict, violation: violation, fields: fields);

  @override
  Rejected<R> map<R>(R Function(T value) convert) =>
      Rejected(table: table, conflict: conflict, violation: violation, fields: _fields);

  @override
  String toString() =>
      'Rejected(${conflict.name} on $table'
      '${fields.isEmpty ? '' : ': ${fields.join(', ')}'})';
}
