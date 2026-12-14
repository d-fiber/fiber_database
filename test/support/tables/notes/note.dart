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

import 'package:fiber_database/fiber_database.dart';

import '../values/note_id.dart';
import '../values/priority.dart';
import 'folder.dart';
import 'label.dart';

/// A note of the user, in a folder or not, with labels.
@Table()
final class Note {
  /// The key SQLite gave it.
  final NoteId id;

  /// What the note says.
  @Indexed()
  final String text;

  /// The folder it is in, deleted with it.
  @References(table: Folder, onDelete: OnChange.cascade)
  final int? folderId;

  /// When it was pinned, `null` while it is not.
  final DateTime? pinnedAt;

  /// How urgent it is.
  final Priority priority;

  /// Its main label, or `null`.
  final Label? label;

  /// Its labels, in the order the user gave them.
  final List<Label> labels;

  /// A note holding [text].
  const Note({
    required this.id,
    required this.text,
    this.folderId,
    this.pinnedAt,
    this.priority = Priority.normal,
    this.label,
    this.labels = const [],
  });
}
