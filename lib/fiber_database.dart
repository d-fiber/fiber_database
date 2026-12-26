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

/// One encrypted database for the whole app, shared by the packages that
/// store data.
///
/// A package declares its models with `@Table`, and the builder writes its
/// typed tables and their migrations: no SQL to write, and a column that
/// does not exist or a value of the wrong type does not compile.
///
/// ```dart
/// @Table(name: 'notes')
/// final class Note {
///   const Note({required this.id, required this.text});
///
///   final int id;
///   final String text;
/// }
///
/// final db = MyAppTables();
/// await db.initialize();
/// db.notes.insert(const NoteDraft(text: 'Buy milk'));
/// final notes = db.notes.all.stream();
/// ```
library;

export 'package:fiber_database/src/annotation/column/column_name.dart';
export 'package:fiber_database/src/annotation/column/default.dart';
export 'package:fiber_database/src/annotation/column/maintained/created_at.dart';
export 'package:fiber_database/src/annotation/column/maintained/updated_at.dart';
export 'package:fiber_database/src/annotation/column/maintained/version.dart';
export 'package:fiber_database/src/annotation/column/references.dart';
export 'package:fiber_database/src/annotation/column/renamed_from.dart';
export 'package:fiber_database/src/annotation/column/searchable.dart';
export 'package:fiber_database/src/annotation/conversion/column_converter.dart';
export 'package:fiber_database/src/annotation/conversion/convert.dart';
export 'package:fiber_database/src/annotation/conversion/converters/uri_converter.dart';
export 'package:fiber_database/src/annotation/conversion/enum_as.dart';
export 'package:fiber_database/src/annotation/index/index.dart';
export 'package:fiber_database/src/annotation/index/indexed.dart';
export 'package:fiber_database/src/annotation/index/unique.dart';
export 'package:fiber_database/src/annotation/key/key_generation.dart';
export 'package:fiber_database/src/annotation/key/primary_key.dart';
export 'package:fiber_database/src/annotation/model/database_view.dart';
export 'package:fiber_database/src/annotation/model/table.dart';
export 'package:fiber_database/src/annotation/module/migration_step.dart';
export 'package:fiber_database/src/annotation/module/seed.dart';
export 'package:fiber_database/src/annotation/module/sql_query.dart';
export 'package:fiber_database/src/annotation/rule/value_rule.dart';
export 'package:fiber_database/src/database/clock/database_clock.dart';
export 'package:fiber_database/src/database/database.dart';
export 'package:fiber_database/src/database/key/database_key.dart';
export 'package:fiber_database/src/database/key/database_key_store.dart';
export 'package:fiber_database/src/database/key/key_name.dart';
export 'package:fiber_database/src/database/key/memory_key_store.dart';
export 'package:fiber_database/src/database/lease/database_lease.dart';
export 'package:fiber_database/src/database/module/database_migration.dart';
export 'package:fiber_database/src/database/module/database_module.dart';
export 'package:fiber_database/src/database/module/module_name.dart';
export 'package:fiber_database/src/database/module/raw_module_name.dart';
export 'package:fiber_database/src/database/recovery/database_recovery.dart';
export 'package:fiber_database/src/database/recovery/database_unreadable_exception.dart';
export 'package:fiber_database/src/error/database_setup_error.dart';
export 'package:fiber_database/src/schema/table/on_change.dart';
export 'package:fiber_database/src/table/client/expired_rows.dart';
export 'package:fiber_database/src/table/client/table_client.dart';
export 'package:fiber_database/src/table/client/unique_columns.dart';
export 'package:fiber_database/src/table/field/column_scope.dart';
export 'package:fiber_database/src/table/field/columns.dart';
export 'package:fiber_database/src/table/field/field.dart';
export 'package:fiber_database/src/table/field/list_column.dart';
export 'package:fiber_database/src/table/field/nullable_relation.dart';
export 'package:fiber_database/src/table/field/sql_encoder.dart';
export 'package:fiber_database/src/table/field/where.dart';
export 'package:fiber_database/src/table/join/query/join_query2.dart';
export 'package:fiber_database/src/table/join/query/join_query3.dart';
export 'package:fiber_database/src/table/join/row/counted.dart';
export 'package:fiber_database/src/table/join/row/joined2.dart';
export 'package:fiber_database/src/table/join/row/joined3.dart';
export 'package:fiber_database/src/table/join/source/joinable.dart';
export 'package:fiber_database/src/table/module_database.dart';
export 'package:fiber_database/src/table/query/aggregate/aggregate_query.dart';
export 'package:fiber_database/src/table/query/aggregate/aggregate_value.dart';
export 'package:fiber_database/src/table/query/aggregate/group.dart';
export 'package:fiber_database/src/table/query/aggregate/grouped_query.dart';
export 'package:fiber_database/src/table/query/aggregate/having_condition.dart';
export 'package:fiber_database/src/table/query/key_query.dart';
export 'package:fiber_database/src/table/query/key_selection.dart';
export 'package:fiber_database/src/table/query/list_selection.dart';
export 'package:fiber_database/src/table/query/page/table_cursor.dart';
export 'package:fiber_database/src/table/query/page/table_page.dart';
export 'package:fiber_database/src/table/query/page/table_page_request.dart';
export 'package:fiber_database/src/table/query/query.dart';
export 'package:fiber_database/src/table/query/search_query.dart';
export 'package:fiber_database/src/table/query/select/select_query.dart';
export 'package:fiber_database/src/table/query/select/selected2.dart';
export 'package:fiber_database/src/table/query/select/selected3.dart';
export 'package:fiber_database/src/table/query/selection.dart';
export 'package:fiber_database/src/table/query/sort_order.dart';
export 'package:fiber_database/src/table/read/loaded.dart';
export 'package:fiber_database/src/table/relation/included.dart';
export 'package:fiber_database/src/table/relation/including_query.dart';
export 'package:fiber_database/src/table/relation/ref.dart';
export 'package:fiber_database/src/table/relation/reverse_column.dart';
export 'package:fiber_database/src/table/relation/reverse_link.dart';
export 'package:fiber_database/src/table/relation/reverse_shape.dart';
export 'package:fiber_database/src/table/relation/through.dart';
export 'package:fiber_database/src/table/row/row_values.dart';
export 'package:fiber_database/src/table/row/sql_values.dart';
export 'package:fiber_database/src/table/row/value_equality.dart';
export 'package:fiber_database/src/table/shape/column_rule.dart';
export 'package:fiber_database/src/table/shape/expiry.dart';
export 'package:fiber_database/src/table/shape/node_shape.dart';
export 'package:fiber_database/src/table/shape/table_shape.dart';
export 'package:fiber_database/src/table/sql/raw_rows.dart';
export 'package:fiber_database/src/table/transfer/module_export.dart';
export 'package:fiber_database/src/table/transfer/table_export.dart';
export 'package:fiber_database/src/table/transfer/transfer_problem.dart';
export 'package:fiber_database/src/table/transfer/transfer_result.dart';
export 'package:fiber_database/src/table/view/view_client.dart';
export 'package:fiber_database/src/table/view/view_query.dart';
export 'package:fiber_database/src/table/view/view_shape.dart';
export 'package:fiber_database/src/table/write/result/field_name.dart';
export 'package:fiber_database/src/table/write/result/violation.dart';
export 'package:fiber_database/src/table/write/result/write_conflict.dart';
export 'package:fiber_database/src/table/write/result/write_result.dart';
export 'package:fiber_database/src/table/write/seed_rows.dart';
export 'package:fiber_database/src/table/write/updates.dart';
export 'package:fiber_observable/fiber_observable.dart' show NotInitializedError, Observable;
