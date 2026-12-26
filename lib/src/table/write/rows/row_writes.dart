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

import 'package:fiber_database/src/table/field/where.dart';
import 'package:fiber_database/src/table/write/rows/row_deletes.dart';
import 'package:fiber_database/src/table/write/rows/row_inserts.dart';
import 'package:fiber_database/src/table/write/rows/row_saves.dart';
import 'package:fiber_database/src/table/write/rows/row_updates.dart';
import 'package:fiber_database/src/table/write/rows/row_writes_base.dart';
import 'package:fiber_database/src/table/write/updates.dart';
import 'package:meta/meta.dart';

/// Every write of a table, by draft, by row or by key, which the table,
/// its queries and its key selections share.
@internal
final class RowWrites<T extends Object, K extends Object, W extends Where<W>, U extends Updates<U>, D extends Object>
    extends RowWritesBase<T, K, W, U, D>
    with RowInserts<T, K, W, U, D>, RowSaves<T, K, W, U, D>, RowUpdates<T, K, W, U, D>, RowDeletes<T, K, W, U, D> {
  /// The writes of [session].
  RowWrites(super.session);
}
