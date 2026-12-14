# fiber_database

[![pub package](https://img.shields.io/pub/v/fiber_database.svg)](https://pub.dev/packages/fiber_database)
[![CI](https://github.com/d-fiber/fiber_database/actions/workflows/ci.yml/badge.svg)](https://github.com/d-fiber/fiber_database/actions/workflows/ci.yml)

One encrypted SQLite database for the whole Flutter app, shared by every package that stores data.

You describe your tables as plain Dart classes marked `@Table`, and the builder writes their typed tables and their migrations, so you never write SQL. Every query is synchronous. The key never leaves the device, so a lost key means lost data: the database moves the unreadable file aside and starts empty.

|             | Android | iOS | Linux           | macOS | Web           | Windows |
|-------------|---------|-----|-----------------|-------|---------------|---------|
| **Support** | Yes     | Yes | Yes (libsecret) | Yes   | Not encrypted | Yes     |

## Installation

```sh
dart pub add fiber_database
dart pub add dev:build_runner
```

The app encrypts the file with SQLite3MultipleCiphers, which its `pubspec.yaml` asks for:

```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc
```

## Usage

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
  final db = await MyAppTables.open();
  db.notes.insert(const NoteDraft(text: 'Buy milk'));
  db.notes.all.stream().listen((notes) => print('${notes.length} notes'));
}
```

`dart run build_runner build` writes `MyAppTables` for the package `my_app`, with one table per model. See the [example app](https://github.com/d-fiber/fiber_database/blob/main/example/lib/main.dart) for a notes screen with a relation, a search and a history of two versions.

In debug builds, the `database` tab of Flutter DevTools shows the modules, their tables, their rows and the last statements. Turn it on in the `devtools_options.yaml` of the app:

```yaml
extensions:
  - fiber_database: true
```

The changes are in [CHANGELOG.md](https://github.com/d-fiber/fiber_database/blob/main/CHANGELOG.md).
