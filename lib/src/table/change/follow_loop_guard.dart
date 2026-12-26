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

import 'package:meta/meta.dart';

/// The guard of the streams of the app.
@internal
final FollowLoopGuard followLoopGuard = FollowLoopGuard._();

/// In a debug build, stops a listener of a stream that writes to the
/// tables it follows at each value: each write makes the stream read and
/// emit again, so the app spins without ever going idle.
///
/// A release build does not use it.
@internal
final class FollowLoopGuard {
  /// How many values in a row may each lead to a write to the tables of
  /// their stream before the guard stops the loop.
  static const int limit = 100;
  _Delivery? _current;

  FollowLoopGuard._();

  /// [stream], whose listener is called synchronously, counting the writes
  /// it makes to [tables].
  Stream<T> wrap<T>({required Stream<T> stream, required Set<String> tables}) => Stream<T>.multi((listener) {
    final delivery = _Delivery(tables);
    final subscription = stream.listen(
      (value) {
        final outer = _current;
        _current = delivery;
        delivery.isWrittenBack = false;
        try {
          listener.addSync(value);
        } finally {
          _current = outer;
          if (!delivery.isWrittenBack) delivery.inARow = 0;
        }
      },
      onError: listener.addErrorSync,
      onDone: listener.closeSync,
    );
    listener
      ..onPause = subscription.pause
      ..onResume = subscription.resume
      ..onCancel = subscription.cancel;
  });

  /// Counts a write to [tables] made by the listener being called, and
  /// throws once it wrote back [limit] times in a row without the event
  /// loop going idle.
  void touched(Iterable<String> tables) {
    final delivery = _current;
    if (delivery == null || delivery.isWrittenBack) return;
    final written = tables.where(delivery.tables.contains);
    if (written.isEmpty) return;
    delivery.isWrittenBack = true;
    if (delivery.inARow++ == 0) {
      Timer.run(() => delivery.inARow = 0);
    }
    if (delivery.inARow <= limit) return;
    delivery.inARow = 0;
    throw AssertionError(
      'A listener of stream() wrote to ${written.first}, which its stream '
      'follows, after each of $limit values in a row: each write makes the '
      'stream read again and emit, so this loop never ends. Write only when '
      'the value differs from what is stored, or move the write out of the '
      'listener.',
    );
  }
}

/// One listener of a guarded stream.
final class _Delivery {
  final Set<String> tables;
  int inARow = 0;
  bool isWrittenBack = false;

  _Delivery(this.tables);
}
