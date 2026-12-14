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

import 'dart:typed_data';

import 'package:fiber_database/fiber_database.dart';

import '../values/note_id.dart';
import '../values/priority.dart';
import '../values/title.dart';

/// A row holding one field of each type a column takes, nullable or not,
/// to check that each one reads back as written.
@Table()
final class Sample {
  /// The key, given by the test.
  final String id;

  /// An int.
  final int integer;

  /// A double.
  final double real;

  /// A bool.
  final bool flag;

  /// A String.
  final String text;

  /// A DateTime.
  final DateTime moment;

  /// A Duration.
  final Duration span;

  /// Bytes.
  final Uint8List bytes;

  /// An enum.
  final Priority priority;

  /// An extension type over a String.
  final Title title;

  /// An int or null.
  final int? maybeInteger;

  /// A double or null.
  final double? maybeReal;

  /// A bool or null.
  final bool? maybeFlag;

  /// A String or null.
  final String? maybeText;

  /// A DateTime or null.
  final DateTime? maybeMoment;

  /// A Duration or null.
  final Duration? maybeSpan;

  /// Bytes or null.
  final Uint8List? maybeBytes;

  /// An enum or null.
  final Priority? maybePriority;

  /// An extension type over an int, or null.
  final NoteId? maybeNote;

  /// A sample with every value given.
  const Sample({
    required this.id,
    required this.integer,
    required this.real,
    required this.flag,
    required this.text,
    required this.moment,
    required this.span,
    required this.bytes,
    required this.priority,
    required this.title,
    this.maybeInteger,
    this.maybeReal,
    this.maybeFlag,
    this.maybeText,
    this.maybeMoment,
    this.maybeSpan,
    this.maybeBytes,
    this.maybePriority,
    this.maybeNote,
  });
}
