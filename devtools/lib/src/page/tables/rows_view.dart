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

import 'package:fiber_database_devtools/src/model/rows_page.dart';
import 'package:fiber_database_devtools/src/page/table_page_opener.dart';
import 'package:fiber_database_devtools/src/service/inspector_service.dart';
import 'package:material_ui/material_ui.dart';

/// A page of the rows of one table, with the buttons to the page before
/// and the page after.
final class RowsView extends StatelessWidget {
  /// The page shown, or `null` before a table is picked.
  final RowsPage? rows;

  /// Opens a page of the rows of a table.
  final TablePageOpener onOpen;
  static const int _pageSize = InspectorService.pageSize;

  /// The view of [rows], which opens another page with [onOpen].
  const RowsView({required this.rows, required this.onOpen, super.key});

  @override
  Widget build(BuildContext context) {
    final rows = this.rows;
    if (rows == null) return const Center(child: Text('Pick a table.'));
    final end = rows.offset + rows.rows.length;
    return Column(
      children: [
        Row(
          children: [
            Text('${rows.table}: ${rows.offset + 1}-$end of ${rows.total}'),
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: rows.offset == 0 ? null : () => onOpen(rows.table, rows.offset - _pageSize),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: end >= rows.total ? null : () => onOpen(rows.table, rows.offset + _pageSize),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: rows.columns.map((column) => DataColumn(label: Text(column))).toList(),
                rows: rows.rows
                    .map((row) => DataRow(cells: row.map((value) => DataCell(Text(value))).toList()))
                    .toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
