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

/// Where the tables read the time: the `@CreatedAt` and `@UpdatedAt` of a
/// write, the age of a row that expires, and the moment a row goes to the
/// trash.
///
/// The app keeps the clock of the system, [systemClock]. A test gives its
/// own to the `initialize` of the generated tables, to check what happens
/// a week later without waiting a week:
///
/// ```dart
/// var now = DateTime.utc(2026, 1, 1);
/// final db = NotesTables();
/// await db.initialize(isInMemory: true, clock: () => now);
/// db.notes.insert(const NoteDraft(text: 'Buy milk'));
/// now = now.add(const Duration(days: 8));
/// db.notes.expired.purge(); // the note, kept 7 days, is gone
/// ```
typedef DatabaseClock = DateTime Function();

/// The clock of the system, the one every table uses unless a test gives
/// another one.
DateTime systemClock() => DateTime.now();
