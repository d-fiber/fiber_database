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

import 'package:fiber_database/fiber_database.dart';

import 'price.dart';

/// Stores a [Price] with its currency, such as `EUR:1250` for 12.50 €, the
/// way a project writes the converter of a type of its own.
final class PriceConverter extends ColumnConverter<Price, String> {
  /// The converter of a [Price].
  const PriceConverter();

  @override
  String toSql(Price value) => '${value.currency.name.toUpperCase()}:${value.cents}';

  /// The [Price] [value] holds.
  ///
  /// Throws a [DatabaseUnknownValueError] when the currency no longer
  /// exists, and a [FormatException] when [value] was not written by this
  /// converter.
  @override
  Price fromSql(String value) {
    final separator = value.indexOf(':');
    if (separator < 0) {
      throw FormatException('"$value" is not a price.', value);
    }
    final code = value.substring(0, separator);
    final currency =
        Currency.values.asNameMap()[code.toLowerCase()] ??
        (throw DatabaseUnknownValueError(value: code, choices: Currency.values));
    return Price(cents: int.parse(value.substring(separator + 1)), currency: currency);
  }
}
