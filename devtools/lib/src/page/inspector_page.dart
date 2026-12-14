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

import 'package:fiber_database_devtools/src/model/logged_statement.dart';
import 'package:fiber_database_devtools/src/model/module_info.dart';
import 'package:fiber_database_devtools/src/model/rows_page.dart';
import 'package:fiber_database_devtools/src/page/statements/statements_tab.dart';
import 'package:fiber_database_devtools/src/page/tables/tables_tab.dart';
import 'package:fiber_database_devtools/src/service/inspector_service.dart';
import 'package:material_ui/material_ui.dart';

/// The page of the extension: the modules and their tables on the left,
/// the rows of the table picked on the right, and the last statements in
/// a second tab.
final class InspectorPage extends StatefulWidget {
  /// The service extensions of the app.
  final InspectorService service;

  /// The page that reads the app through [service].
  const InspectorPage({required this.service, super.key});

  @override
  State<InspectorPage> createState() => _InspectorPageState();
}

final class _InspectorPageState extends State<InspectorPage> {
  List<ModuleInfo> _modules = const [];
  RowsPage? _rows;
  List<LoggedStatement> _statements = const [];
  bool _isLogging = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _guard(Future<void> Function() read) async {
    try {
      await read();
      if (mounted) {
        setState(() => _error = null);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = '$error');
      }
    }
  }

  Future<void> _refresh() => _guard(() async {
    final modules = await widget.service.modules();
    final statements = await widget.service.statements();
    setState(() {
      _modules = modules;
      _statements = statements;
    });
  });

  void _open({required String table, required int offset}) => unawaited(_openPage(table: table, offset: offset));

  Future<void> _openPage({required String table, required int offset}) => _guard(() async {
    final rows = await widget.service.rows(table: table, offset: offset);
    setState(() => _rows = rows);
  });

  Future<void> _toggleLog(bool isEnabled) => _guard(() async {
    final statements = await widget.service.statements(isEnabled: isEnabled);
    setState(() {
      _isLogging = isEnabled;
      _statements = statements;
    });
  });

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        Row(
          children: [
            const Expanded(
              child: TabBar(
                tabs: [
                  Tab(text: 'Tables'),
                  Tab(text: 'Statements'),
                ],
              ),
            ),
            IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _refresh),
          ],
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(error, style: const TextStyle(color: Colors.red)),
          ),
        Expanded(
          child: TabBarView(
            children: [
              TablesTab(
                modules: _modules,
                rows: _rows,
                onOpen: (table, offset) => _open(table: table, offset: offset),
              ),
              StatementsTab(statements: _statements, isLogging: _isLogging, onLoggingChanged: _toggleLog),
            ],
          ),
        ),
      ],
    ),
  );
}
