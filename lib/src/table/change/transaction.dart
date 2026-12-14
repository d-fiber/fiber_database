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

import 'package:fiber_database/src/error/database_setup_error.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/common.dart';

/// Runs [action] in a transaction of [database], and returns what it
/// returns: every write of [action] is kept, or none when it throws, which
/// this function throws again.
///
/// A transaction inside another one undoes only its own writes when it
/// throws. The tables changed are announced once the outermost transaction
/// ends.
///
/// Throws a [DatabaseAsyncTransactionError] when [action] returns a
/// `Future`, since the transaction would end before it.
@internal
R runTransaction<R>({required CommonDatabase database, required R Function() action}) {
  final changes = TableChanges.of(database);
  final isOutermost = database.autocommit;
  final savepoint = 'database_${changes.depth}';
  database.execute(isOutermost ? 'BEGIN IMMEDIATE' : 'SAVEPOINT $savepoint');
  changes.begin();
  var isCommitted = false;
  try {
    final result = action();
    if (result is Future<Object?>) {
      result.ignore();
      throw DatabaseAsyncTransactionError();
    }
    database.execute(isOutermost ? 'COMMIT' : 'RELEASE $savepoint');
    isCommitted = true;
    return result;
  } on Object {
    if (isOutermost) {
      if (!database.autocommit) {
        database.execute('ROLLBACK');
      }
    } else if (!database.autocommit) {
      database
        ..execute('ROLLBACK TO $savepoint')
        ..execute('RELEASE $savepoint');
    }
    rethrow;
  } finally {
    changes.end(isCommitted);
  }
}
