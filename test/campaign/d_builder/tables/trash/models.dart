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

/// A folder of the trash campaign, kept aside when deleted.
@Table(isSoftDelete: true)
final class Folder {
  /// The key SQLite gave it.
  final int id;

  /// What it is called.
  final String name;

  /// A folder named [name].
  const Folder({required this.id, required this.name});
}

/// A note in a folder, trashed with it.
@Table(isSoftDelete: true)
final class Note {
  /// The key SQLite gave it.
  final int id;

  /// What it says.
  final String text;

  /// A code no two live notes share.
  @Unique()
  final String code;

  /// The folder it is in, deleted with it.
  @References(onDelete: OnChange.cascade)
  final Folder folder;

  /// When it was written.
  @CreatedAt()
  final DateTime createdAt;

  /// When it was last written.
  @UpdatedAt()
  final DateTime updatedAt;

  /// A note holding [text], in [folder].
  const Note({
    required this.id,
    required this.text,
    required this.code,
    required this.folder,
    required this.createdAt,
    required this.updatedAt,
  });
}

/// A file attached to a note, trashed with it.
@Table(isSoftDelete: true)
final class Attachment {
  /// The key SQLite gave it.
  final int id;

  /// The name of the file.
  final String name;

  /// The note it belongs to, deleted with it.
  @References(onDelete: OnChange.cascade)
  final Note note;

  /// An attachment [name] of [note].
  const Attachment({required this.id, required this.name, required this.note});
}

/// A pin on a note, with no trash of its own.
@Table()
final class Pin {
  /// The key SQLite gave it.
  final int id;

  /// The pinned note, deleted with it.
  @References(onDelete: OnChange.cascade)
  final Note note;

  /// A pin of [note].
  const Pin({required this.id, required this.note});
}

/// A draft that may sit in a folder, kept when the folder goes.
@Table(isSoftDelete: true)
final class Draft {
  /// The key SQLite gave it.
  final int id;

  /// The folder it sits in, set to null when the folder is deleted.
  @References(onDelete: OnChange.setNull)
  final Folder? folder;

  /// A draft in [folder].
  const Draft({required this.id, this.folder});
}

/// A page seen, forgotten after a day.
@Table(expiresAfter: Duration(days: 1))
final class Visit {
  /// The key SQLite gave it.
  final int id;

  /// The page seen.
  final String page;

  /// When it was seen.
  @CreatedAt()
  final DateTime createdAt;

  /// A visit of [page].
  const Visit({required this.id, required this.page, required this.createdAt});
}
