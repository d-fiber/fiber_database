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

import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:meta/meta.dart';

/// A view of a module, declared by a `@DatabaseView` class: its name and
/// the query it runs, as the history keeps it.
@immutable
final class ViewSchema {
  /// The name of the view, starting with the name of its module.
  final String name;

  /// The `SELECT` statement of the view.
  final String query;

  /// The view [name] that runs [query].
  const ViewSchema({required this.name, required this.query});

  /// The statement that creates this view.
  String get createSql => 'CREATE VIEW ${sqlIdentifier.quote(name)} AS $query';

  /// The statement that drops this view.
  String get dropSql => 'DROP VIEW IF EXISTS ${sqlIdentifier.quote(name)}';

  @override
  bool operator ==(Object other) => other is ViewSchema && other.name == name && other.query == query;

  @override
  int get hashCode => Object.hash(name, query);
}
