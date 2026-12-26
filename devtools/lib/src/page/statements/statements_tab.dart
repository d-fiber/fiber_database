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

import 'package:fiber_database_devtools/src/model/logged_statement.dart';
import 'package:material_ui/material_ui.dart';

/// The tab of the last statements of the typed tables, with the switch
/// that turns their log on.
final class StatementsTab extends StatelessWidget {
  /// The last statements, the newest first.
  final List<LoggedStatement> statements;

  /// Whether the app logs the statements of its typed tables.
  final bool isLogging;

  /// Turns the log of the statements on or off.
  final ValueChanged<bool> onLoggingChanged;

  /// The tab of [statements], whose log is on when [isLogging], turned on
  /// or off with [onLoggingChanged].
  const StatementsTab({required this.statements, required this.isLogging, required this.onLoggingChanged, super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SwitchListTile(
        title: const Text('Log the statements of the typed tables'),
        value: isLogging,
        onChanged: onLoggingChanged,
      ),
      Expanded(
        child: ListView(
          children: statements
              .map(
                (statement) =>
                    ListTile(dense: true, title: Text(statement.sql), trailing: Text('${statement.micros} µs')),
              )
              .toList(),
        ),
      ),
    ],
  );
}
