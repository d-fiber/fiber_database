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

import 'package:fiber_database_devtools/src/model/module_info.dart';
import 'package:fiber_database_devtools/src/model/rows_page.dart';
import 'package:fiber_database_devtools/src/page/table_page_opener.dart';
import 'package:fiber_database_devtools/src/page/tables/module_list.dart';
import 'package:fiber_database_devtools/src/page/tables/rows_view.dart';
import 'package:material_ui/material_ui.dart';

/// The tab of the tables: the modules and their tables on the left, the
/// rows of the table picked on the right.
final class TablesTab extends StatelessWidget {
  /// The modules, none while the database is closed.
  final List<ModuleInfo> modules;

  /// The page shown, or `null` before a table is picked.
  final RowsPage? rows;

  /// Opens a page of the rows of a table.
  final TablePageOpener onOpen;

  /// The tab of [modules] and of the page [rows], which opens a page of a
  /// table with [onOpen].
  const TablesTab({required this.modules, required this.rows, required this.onOpen, super.key});

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 280,
        child: ModuleList(modules: modules, selectedTable: rows?.table, onOpen: onOpen),
      ),
      const VerticalDivider(width: 1),
      Expanded(
        child: RowsView(rows: rows, onOpen: onOpen),
      ),
    ],
  );
}
