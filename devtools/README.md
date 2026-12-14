# fiber_database_devtools

The DevTools extension of the [fiber_database](https://github.com/d-fiber/fiber_database) package: a `database` tab that shows the modules of the database of the running app, their tables, their rows page by page, and the last statements of the typed tables with their timings.

You do not add this package to your app. It is the Flutter web app behind the tab, built into `extension/devtools` of fiber_database, so it ships with the database package. The database answers the tab in debug mode only, so a release build carries none of it.

## Usage

Turn the extension on in the `devtools_options.yaml` next to the pubspec of the app:

```yaml
extensions:
  - fiber_database: true
```

## Build

From this folder, the tab is built into the package with:

```sh
dart run devtools_extensions build_and_copy --source=. --dest=../extension/devtools
```

The changes are in [CHANGELOG.md](CHANGELOG.md).
