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

import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:fiber_database/src/table/change/follow_loop_guard.dart';
import 'package:fiber_database/src/table/change/table_changes.dart';
import 'package:fiber_database/src/table/module_database.dart';
import 'package:fiber_database/src/table/sql/statement_cache.dart';
import 'package:fiber_observable/fiber_observable.dart';
import 'package:meta/meta.dart';

/// The rows [read] returns, then the rows again after each write of one of
/// [tables] through the typed tables of [owner].
///
/// The writes of one run of the event loop lead to a single read, and a
/// write rolled back leads to none. Each listener reads on its own. A read
/// that throws is an error of the stream, which goes on. The stream ends
/// when the lease of [owner] is released, and when the database closes; a
/// listener that starts after the release gets a `NotInitializedError`,
/// then the end.
///
/// When [isDistinct], a read whose rows hold the same values as the last
/// rows emitted emits nothing: the values the database returned are
/// compared, so a model needs no `==` for it. Otherwise every read emits.
@internal
Stream<List<R>> followedRows<R>({
  required ModuleDatabase owner,
  required Set<String> tables,
  required List<R> Function() read,
  bool isDistinct = true,
}) {
  final stream = ComputedObservable<List<R>>(
    read: isDistinct ? () => _recorded(read) : read,
    changes: () {
      final lease = owner.currentLease;
      if (lease == null || lease.isReleased) return const Stream<void>.empty();
      return TableChanges.of(lease.database).seenBy(lease: lease, tables: tables);
    },
    same: isDistinct ? _sameRows : _never,
  ).stream;
  var isGuarded = false;
  assert(() {
    isGuarded = true;
    return true;
  }(), '');
  return isGuarded ? followLoopGuard.wrap(stream: stream, tables: tables) : stream;
}

/// The values the database returned for each list a stream emitted.
final Expando<List<List<List<Object?>>>> _rawOf = Expando('the values read for a list');

List<R> _recorded<R>(List<R> Function() read) {
  final raw = <List<List<Object?>>>[];
  final rows = StatementCache.recording(raw: raw, read: read);
  if (raw.isNotEmpty) {
    _rawOf[rows] = raw;
  }
  return rows;
}

bool _never(Object? previous, Object? next) => false;

const DeepCollectionEquality _deep = DeepCollectionEquality();

/// Whether [previous] and [next] hold the same values: those the database
/// returned for them, or else the rows themselves.
bool _sameRows<R>(List<R> previous, List<R> next) {
  if (identical(previous, next)) return true;
  final before = _rawOf[previous];
  final after = _rawOf[next];
  if (before != null && after != null) return _sameValues(before: before, after: after);
  return _deep.equals(previous, next);
}

bool _sameValues({required List<List<List<Object?>>> before, required List<List<List<Object?>>> after}) {
  if (before.length != after.length) return false;
  for (var statement = 0; statement < before.length; statement++) {
    final a = before[statement];
    final b = after[statement];
    if (a.length != b.length) return false;
    for (var row = 0; row < a.length; row++) {
      final x = a[row];
      final y = b[row];
      if (x.length != y.length) return false;
      for (var column = 0; column < x.length; column++) {
        if (!_sameValue(a: x[column], b: y[column])) return false;
      }
    }
  }
  return true;
}

bool _sameValue({required Object? a, required Object? b}) {
  if (a is Uint8List && b is Uint8List) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
  return a == b;
}
