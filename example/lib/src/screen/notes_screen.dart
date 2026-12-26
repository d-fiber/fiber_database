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

import 'dart:async';

import 'package:database_example/gen/database/tables.g.dart';
import 'package:database_example/src/note.dart';
import 'package:database_example/src/priority.dart';
import 'package:database_example/src/screen/note_composer.dart';
import 'package:database_example/src/screen/note_filters.dart';
import 'package:database_example/src/screen/note_tile.dart';
import 'package:material_ui/material_ui.dart';

final class NotesScreen extends StatefulWidget {
  final DatabaseExampleTables tables;

  const NotesScreen({required this.tables, super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

final class _NotesScreenState extends State<NotesScreen> {
  late final DatabaseExampleTables _database = widget.tables;
  final TextEditingController _text = TextEditingController();
  Priority _priority = Priority.normal;
  bool _isPinnedOnly = false;
  String _search = '';
  List<Note> _firstNotes = const <Note>[];
  Stream<List<Note>> _notes = const Stream<List<Note>>.empty();

  @override
  void initState() {
    super.initState();
    _followNotes();
  }

  @override
  void dispose() {
    _text.dispose();
    unawaited(_database.dispose());
    super.dispose();
  }

  void _followNotes() {
    final sorted = _database.notes
        .order(column: (o) => o.pinnedAt, isDescending: true)
        .order(column: (o) => o.id, isDescending: true);
    if (!_isPinnedOnly && _search.isEmpty) {
      _firstNotes = sorted.get();
      _notes = sorted.stream();
      return;
    }
    final filtered = sorted.where((o) {
      if (_isPinnedOnly) {
        o.pinnedAt.isNotNull();
      }
      if (_search.isNotEmpty) {
        o.text.containsIgnoringCase(_search);
      }
      return o;
    });
    _firstNotes = filtered.get();
    _notes = filtered.stream();
  }

  void _filter(VoidCallback change) => setState(() {
    change();
    _followNotes();
  });

  void _add() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _database.notes.insert(NoteDraft(text: text, priority: _priority));
    _text.clear();
  }

  void _togglePin(Note note) => _database.notes
      .where((o) => o.id.eq(note.id))
      .update((o) => o.pinnedAt(note.pinnedAt == null ? DateTime.now() : null));

  void _startOver() => _database.transaction(() {
    _database.notes.all.delete();
    _database.notes.insert(const NoteDraft(text: 'Welcome'));
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notes'),
      actions: [IconButton(tooltip: 'Start over', onPressed: _startOver, icon: const Icon(Icons.restart_alt))],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: NoteComposer(
            controller: _text,
            priority: _priority,
            onPriorityChanged: (priority) => setState(() => _priority = priority),
            onAdd: _add,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: NoteFilters(
            isPinnedOnly: _isPinnedOnly,
            onSearchChanged: (text) => _filter(() => _search = text),
            onPinnedOnlyChanged: (isPinnedOnly) => _filter(() => _isPinnedOnly = isPinnedOnly),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Note>>(
            initialData: _firstNotes,
            stream: _notes,
            builder: (_, snapshot) => ListView(
              children: (snapshot.data ?? const <Note>[])
                  .map(
                    (note) => NoteTile(
                      note: note,
                      onTogglePin: () => _togglePin(note),
                      onDelete: () => _database.notes.key(note.id).delete(),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ],
    ),
  );
}
