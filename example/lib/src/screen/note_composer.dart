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

import 'package:database_example/src/priority.dart';
import 'package:material_ui/material_ui.dart';

final class NoteComposer extends StatelessWidget {
  final TextEditingController controller;

  final Priority priority;

  final ValueChanged<Priority> onPriorityChanged;

  final VoidCallback onAdd;

  const NoteComposer({
    required this.controller,
    required this.priority,
    required this.onPriorityChanged,
    required this.onAdd,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          key: const Key('new note'),
          controller: controller,
          decoration: const InputDecoration(labelText: 'New note'),
          onSubmitted: (_) => onAdd(),
        ),
      ),
      FilterChip(
        label: const Text('High'),
        selected: priority == Priority.high,
        onSelected: (isHigh) => onPriorityChanged(isHigh ? Priority.high : Priority.normal),
      ),
      IconButton(tooltip: 'Add', onPressed: onAdd, icon: const Icon(Icons.add)),
    ],
  );
}
