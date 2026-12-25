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

import 'dart:math';

import 'package:meta/meta.dart';

/// The generator of the keys of the tables.
@internal
final KeyGenerator keyGenerator = KeyGenerator._();

/// Gives the keys of `@PrimaryKey.uuid()` and `@PrimaryKey.ulid()`, from a
/// secure random source.
@internal
final class KeyGenerator {
  KeyGenerator._();

  final Random _random = Random.secure();
  static const String _hex = '0123456789abcdef';

  /// The letters of the base 32 of Crockford, which a ULID writes.
  static const String _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// A random UUID version 4, in lowercase, with its dashes.
  String uuid() {
    final bytes = [for (var index = 0; index < 16; index++) _random.nextInt(256)];
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final text = StringBuffer();
    for (var index = 0; index < 16; index++) {
      if (index == 4 || index == 6 || index == 8 || index == 10) {
        text.write('-');
      }
      text
        ..write(_hex[bytes[index] >> 4])
        ..write(_hex[bytes[index] & 0x0f]);
    }
    return '$text';
  }

  /// The millisecond of the last ULID given.
  int _lastTime = -1;

  /// The 16 random digits of the last ULID given, in base 32.
  final List<int> _lastRandom = List<int>.filled(16, 0);

  /// A ULID: the milliseconds of [now] since the epoch on 10 characters,
  /// then 80 random bits on 16, so that the keys sort by their time.
  ///
  /// Two ULIDs of the same millisecond, or of a clock set back, still sort
  /// in the order they were given: the later one takes the time of the
  /// first and its random part plus one, as the monotonic ULIDs do.
  String ulid(DateTime now) {
    var time = now.millisecondsSinceEpoch;
    if (time <= _lastTime) {
      time = _lastTime;
      if (!_increment(_lastRandom)) {
        time++;
        _fillRandom();
      }
    } else {
      _fillRandom();
    }
    _lastTime = time;
    final head = List<String>.filled(10, '0');
    for (var index = 9; index >= 0; index--) {
      head[index] = _crockford[time % 32];
      time ~/= 32;
    }
    final text = StringBuffer()..writeAll(head);
    for (final digit in _lastRandom) {
      text.write(_crockford[digit]);
    }
    return '$text';
  }

  void _fillRandom() {
    for (var index = 0; index < 16; index++) {
      _lastRandom[index] = _random.nextInt(32);
    }
  }

  /// Adds one to [digits] in base 32, and returns whether it did not
  /// overflow.
  bool _increment(List<int> digits) {
    for (var index = digits.length - 1; index >= 0; index--) {
      if (digits[index] < 31) {
        digits[index]++;
        return true;
      }
      digits[index] = 0;
    }
    return false;
  }
}
