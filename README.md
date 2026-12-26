<h1 align="center">fiber_database</h1>

<p align="center">
  <strong>One encrypted SQLite database for the whole Flutter app, shared by every package that stores data.</strong>
</p>

<p align="center">
  <a href="https://pub.dev/packages/fiber_database"><img src="https://img.shields.io/pub/v/fiber_database.svg" alt="pub version"></a>
  <a href="https://github.com/d-fiber/fiber_database/actions/workflows/ci.yml"><img src="https://github.com/d-fiber/fiber_database/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="https://pub.dev/packages/fiber_database/score"><img src="https://img.shields.io/pub/points/fiber_database" alt="pub points"></a>
  <a href="https://github.com/d-fiber/fiber_database/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-proprietary-lightgrey.svg" alt="License"></a>
</p>

<p align="center">
  <a href="https://pub.dev/documentation/fiber_database/latest/">API reference</a> |
  <a href="https://github.com/d-fiber/fiber_database/blob/main/example/lib/main.dart">Example</a> |
  <a href="https://github.com/d-fiber/fiber_database/blob/main/CHANGELOG.md">Changelog</a>
</p>

You describe your tables as plain Dart classes marked `@Table`, and the builder writes their typed tables and their migrations, so you never write SQL. Every query is synchronous. The key never leaves the device, so a lost key means lost data: the database moves the unreadable file aside and starts empty, unless it is initialized with `isRecoveryAllowed: false`, as code woken in the background should.

|             | Android | iOS | Linux           | macOS | Web           | Windows |
|-------------|---------|-----|-----------------|-------|---------------|---------|
| **Support** | Yes     | Yes | Yes (libsecret) | Yes   | Not encrypted | Yes     |

## Features

- **Encrypted on the device.** SQLite3MultipleCiphers with a random key kept in the Keychain, the Android Keystore, DPAPI or libsecret.
- **Migrations written for you.** Each published version of the models is recorded, an added table or column gets its migration on its own, and a change that could lose rows stops the build with the step to write.
- **Typed queries.** Filters, joins, full-text search, aggregates and pages on typed columns, and `stream()` on any query to follow its rows.
- **Shared by every package.** Each package owns a module of tables, prefixed with its name, in the one file of the app.
- **DevTools tab.** In debug builds, the modules, their tables, their rows and the last statements with their timings.

## Installation

```sh
flutter pub add fiber_database
flutter pub add dev:build_runner
```

The app encrypts the file with SQLite3MultipleCiphers, which its `pubspec.yaml` asks for:

```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc
```

## Quick start

```dart
import 'package:fiber_database/fiber_database.dart';
import 'package:my_app/gen/database/tables.g.dart';

@Table(name: 'notes')
final class Note {
  final int id;
  final String text;

  const Note({required this.id, required this.text});
}

Future<void> main() async {
  final db = MyAppTables();
  await db.initialize();
  final note = db.notes.insert(const NoteDraft('Buy milk')).orThrow();
  db.notes.all.stream().listen((notes) => print('${notes.length} notes'));
  db.notes.key(note.id).update((o) => o.text('Buy oat milk'));
  db.notes.key(note.id).delete();
  await db.dispose();
}
```

`dart run build_runner build` writes `MyAppTables` for the package `my_app`, with one table per model and a draft, `NoteDraft`, for the rows to insert. Building `MyAppTables()` reads nothing; `initialize` opens the database and brings the tables up to date, and `isInitialized` tells when it is done.

Every read and write names its rows first, then what to do with them: `all`, `key(id)`, `keys(ids)`, `where(...)` or `order(...)`, then `get()`, `stream()`, `count()`, `exists()`, `update(...)` or `delete()`. A DAO hands them out as a `ListSelection` or a `KeySelection`:

```dart
final class NotesDao {
  NotesDao(this._db);

  final MyAppTables _db;

  ListSelection<Note> get all => ListSelection.of(_db.notes.order(column: (o) => o.text));

  KeySelection<Note> key(int id) => KeySelection.of(_db.notes.key(id));

  void save(Note note) => _db.notes.save(note).orThrow();
}
```

The `database` tab of Flutter DevTools is turned on in the `devtools_options.yaml` of the app:

```yaml
extensions:
  - fiber_database: true
```

## Documentation

- [API reference](https://pub.dev/documentation/fiber_database/latest/) for the annotations, the queries and the writes.
- [Example](https://github.com/d-fiber/fiber_database/blob/main/example/lib/main.dart) for a notes screen with a relation, a search and a history of two versions.
- [Changelog](https://github.com/d-fiber/fiber_database/blob/main/CHANGELOG.md) for the changes of each version.

## License

Copyright (C) 2026 Fiber. All rights reserved. The terms are in [LICENSE](https://github.com/d-fiber/fiber_database/blob/main/LICENSE).
