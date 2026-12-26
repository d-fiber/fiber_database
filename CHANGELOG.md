## 3.0.0

### Breaking changes

Every read and write of a table names its rows with a selector, then says what to do with them: `db.notes.key(id).get()`, `db.notes.all.delete()`, `db.notes.keys(ids).delete()`. The generated tables are built with no I/O, then set up with `initialize`, and expose `isInitialized`. Migration: replace each name as the table below says.

| Removed | Replacement |
|---|---|
| `table.find(id)` | `table.key(id).get()` |
| `table.resolve(ref)` | `table.key(ref.id).get()` |
| generated `ref.load(tables)` | `ref.get(tables)` |
| `table.delete(row)` | `table.key(row.id).delete()` |
| `table.deleteEach(keys)` | `table.keys(keys).delete()` |
| `table.restore(id)` | `table.key(id).restore()` |
| `table.purge(id)` | `table.key(id).purge()` |
| `table.purgeExpired()` | `table.expired.purge()` |
| `table.updateByKey(key: k, values: v)` | `table.key(k).update(v)` |
| `table.upsert(row)` | `table.save(row)` |
| `table.upsertAll(rows)` | `table.all.save(rows)` |
| `table.upsertBy(draft: d, onConflict: pick, onUpdate: u)` | `table.unique(pick).save(d, onUpdate: u)` |
| `table.mergeBy(draft: d, onConflict: pick, onUpdate: u)` | `table.unique(pick).merge(d, onUpdate: u)` |
| `table.insertAll(drafts)` | `table.all.insert(drafts)` |
| `table.all.entireTable().delete()` / `.update(v)` | `table.all.delete()` / `table.all.update(v)` |
| `Query<T, W, U>` | `Query<T, W, U, D>`, `D` being what an insert takes |
| `DatabaseKeyStore.read()` / `write(key)` | `get()` / `save(key)`, on `MemoryKeyStore` too |
| `await XTables.open(database:, keys:, clock:)` | `final tables = XTables(); await tables.initialize(database:, keys:, clock:);` |
| `await XTables.inMemory(clock:)` | `final tables = XTables(); await tables.initialize(isInMemory: true, clock:);` |
| `ModuleDatabase(lease)` | `ModuleDatabase(module)`, the lease taken by `initialize` |
| `ModuleDatabase.close()` | `await ModuleDatabase.dispose()` |
| `ModuleDatabase.leaseInMemory(module)` | `initialize(isInMemory: true)` of the generated tables |
| `DatabaseNotInitializedError` | `NotInitializedError`, from fiber_observable, which this package exports |
| `DatabaseLeaseReleasedError` | `NotInitializedError` |

* The generated `<Package>Tables` are built with `<Package>Tables()`, which reads nothing, then set up with `await tables.initialize()`. `isInitialized` turns `true` once it completes and `false` after `dispose`. A second `initialize` returns at once, two at the same time share one setup, and `initialize` after `dispose` sets the tables up again. A read before `initialize` completes, or after `dispose`, throws a `NotInitializedError` naming the tables. Its arguments `isInMemory`, `database`, `keys` and `clock` are public, as `inMemory` and `open` were, so the testing helpers and the hosts of other packages can pass them on. `Database.initialize`, `Database.open` and `Database.lease` take `database`, `keys` and `clock` the same way, and `MemoryKeyStore` is no longer `@visibleForTesting`, so a testing helper in the `lib` of a package can build one.
* A released `DatabaseLease`, and `Database.lease`, `versionOf`, `compact` and `rotateKey` while the database is not initialized, throw a `NotInitializedError`. A stream of a query whose tables are disposed gives a `NotInitializedError`, then ends. A switch over `DatabaseSetupError` loses two cases.
* `table.all` and an ordered query delete and update too: the `entireTable()` guard is gone, `all.delete()` empties the table on purpose.
* `table.keys(keys).delete()` reads the rows as any query does, so it no longer counts an expired row, which the next purge deletes anyway.
* `DatabaseNotUniqueError` says `unique on <table> picks <columns>`.
* `insert`, `all.insert` and `save` give back a text that holds a lone surrogate as it is stored, with U+FFFD in place of the surrogate. They used to give back the text as written, so the returned row differed from the one `key(id).get()` reads. Migration: none; compare with the row read back if the code relied on the surrogate.
* `page` throws a `StateError` on a query that has a `limit` or an `offset`. It used to drop them without notice and read every row past the cursor. Migration: remove the `limit` and `offset`, which the size and the cursor of the `TablePageRequest` replace.
* `sum` of an `int` column, and the grouped `sum`, throw a `DatabaseSumOverflowError` instead of a `SqliteException` when the total passes the largest `int`. A switch over `DatabaseSetupError` gets a new case. Migration: catch `DatabaseSumOverflowError` in place of `SqliteException`.

### Features

* `Selection`, `ListSelection` and `KeySelection`, the selections every query and every key of a table are. `ListSelection.of(query)` and `KeySelection.of(table.key(id))` make the selections a DAO hands out, whose `delete` throws a `DatabaseWriteRejectedError` when the table refuses it.
* `table.key(id)`, a `KeyQuery`: `get`, `require`, `stream`, `count`, `exists`, `delete`, `update(values)`, `restore` and `purge` of the row of one key.
* `table.keys(ids)`, `table.unique(pick)` with `save` and `merge`, `table.expired` with `purge`, `all.save(rows)` and `all.insert(drafts)`.
* `DatabaseRecovery.path`, the database file that could not be read, next to `quarantined`, the file it was moved to. The package no longer writes the recovery to the console: `Database.recovery` carries it, for the app or fiber_log to report.
* Requires `fiber_observable` 4.0.0, for `Initializable` and `NotInitializedError`.

## 2.0.1

* Requires `fiber_observable` 3.0.4 and `sqlite3` 3.9.4 or later, their latest versions. fiber_observable 3.0.4 accepts fiber_parity 2.0.0, so an app can use both.

## 2.0.0

### Breaking changes

* `Database`, `SqlValues` and `ValueEquality` are extension types with a private constructor instead of abstract final classes. Their static members are the same: `Database.open`, `SqlValues.dateTime`, `ValueEquality.bytes` and every other call compile unchanged, as does the code written by earlier versions of the builder. A test on their runtime type, an `is` check or a mock of them no longer works. Migration: none for code that calls their members.
* `like` throws an `ArgumentError` for a pattern that holds the NUL character, and never matches a text that holds one. It used to match the part before the NUL, so that a row could be kept without matching the pattern. Migration: remove the NUL from the pattern, or use `contains`, which matches a NUL.
* `importJson` refuses, with `TransferProblem.constraint`, a backup holding a value the tables cannot read, such as the name or the index of a value the enum does not have. Such a backup used to be accepted, and every read of the table threw after. Migration: none; a backup this package wrote is imported as before.
* `containsIgnoringCase` is written as `instr(lower(column), lower(text))` instead of `LIKE`: it still folds the letters from A to Z only, and now matches texts that hold the NUL character. Migration: none.
* The internal helpers `SqlIdentifier`, `KeyGenerator`, `FollowLoopGuard`, `QueryLog` and `DatabaseInspector`, under `lib/src` and marked `@internal`, are single instances (`sqlIdentifier`, `keyGenerator`, `followLoopGuard`, `queryLog`, `databaseInspector`) instead of classes of static members, as are the annotation checkers of the builder. Migration: none for code that uses the public API.

### Fixes

* `Database.rotateKey` runs the rotations asked for at the same time one after the other. Two rotations at once shared the key stored aside, so that one could delete the key of the other: a crash, or a key store that failed, before the second stored its key left the file without a key, and the next open moved it aside and started empty. A rotation after one that could not store its key now stores that key first.
* `isIn` of more than 100 texts finds the rows of a text that holds a lone surrogate, as `isIn` of fewer values does.
* `startsWith` and `endsWith` match texts that hold the NUL character as Dart does: they compared the text only up to its first NUL.

## 1.2.2

* A connection waits for the lock of another one from its first statement. The setup of the file used to run before the wait was set, so opening the database while another connection wrote to it, such as a job woken by the system while the app writes, failed at once with `database is locked`.
* Requires `fiber_observable` 3.0.3 or later, its latest version.

## 1.2.1

* Requires `fiber_observable` 3.0.1 or later, its latest version.

## 1.2.0

* Requires `fiber_observable` 3.0.0 or later, its latest version. The `Observable` this package exports is the same as before: only `ObservableBoolean`, which it does not export, changed.

## 1.1.3

* Adds `isRecoveryAllowed` to `Database.initialize` and `Database.open`. Set to `false`, a file that cannot be read with the key of the device is never moved aside and the key store is never touched: the open throws a `DatabaseUnreadableException`, and the next open tries again. Use it where no user is there, such as a job woken by the system right after a reboot.

## 1.1.2

* Requires `fiber_observable` 2.1.0 or later, its latest version.

## 1.1.1

* Requires `path_provider` 2.1.7 or later, its latest version.

## 1.1.0

* Adds `Database.reset()`, for tests: it closes the database and forgets every lease, so that the next test opens its own database even when a package never released its lease. A lease taken before it reads as released.
* Requires `fiber_observable` 2.0.0 or later, its latest version (`toObservable()` is now `observable()`).

## 1.0.1

* Requires `fiber_observable` 1.0.1, `analyzer` 14.8.0, `collection` 1.19.1, `dart_style` 3.1.14, `glob` 2.2.0, `meta` 1.19.0, `pub_semver` 2.2.1 and `sqlite3` 3.9.3 or later, their latest versions.
* Builds the DevTools extension on `devtools_extensions` and `devtools_app_shared` 0.6.

## 1.0.0

* Adds `Database`, one SQLite database for the whole app, kept in `app.sqlite` in the support folder of the app and shared by every package that stores data.
* Encrypts the file with SQLite3MultipleCiphers (ChaCha20-Poly1305), with a random key kept in the Keychain, the Android Keystore, DPAPI or libsecret, which never leaves the device. Throws a `DatabaseNotEncryptedError` when the app is built without the `sqlite3mc` hooks block.
* Adds `DatabaseModule`, `ModuleName` and `DatabaseMigration`, the tables a package owns, prefixed with its name, and their migrations in SQL or in Dart.
* Adds `Database.open`, which opens the file with the first lease, runs the missing migrations of a module in one transaction and returns a `DatabaseLease`; the file closes with the last `release()`.
* Adds `Database.isInitialized`, an `Observable<bool>`, and `Database.leaseCount` and `Database.versionOf` for tests.
* Moves an unreadable file aside as `app.sqlite.unreadable-<time>`, keeps the two most recent, starts an empty file and reports it through `Database.recovery` (`DatabaseRecovery`, `DatabaseRecoveryReason`). Reads a failing key store again three times, then throws a `DatabaseKeyUnavailableError` and leaves the file as it is.
* Leaves the file out of the device backups, unless `Database.initialize` or `Database.open` takes `isExcludedFromBackup: false`.
* Adds `Database.compact` to give back the space of deleted rows, and `Database.rotateKey` to encrypt the file with a new `DatabaseKey`.
* Adds `DatabaseKeyStore.secure`, `KeyName` and, in `package:fiber_database/testing.dart`, `MemoryKeyStore` and `inMemoryDatabase`.
* Stores the database in the IndexedDB of the site on the web, without encryption.
* Adds `DatabaseSetupError` and its cases, each with a `name` and a `message` that says what to change.
* Adds the `tables` builder, which writes `lib/gen/database/tables.g.dart` for the `@Table` models of a package, and records each published version in `lib/gen/database/schema.g.dart`, the history the migrations replay.
* Generates `<Package>Tables`, with `open`, `inMemory`, `close`, `transaction`, `exportJson` and `importJson`, a `TableClient` per model, drafts, typed columns, typed updates, `copyWith` and a `<Model>Equality` mixin.
* Adds the builder options `module`, to name the module, `modules`, to split a package into several modules each written to `lib/gen/database/<module>.tables.g.dart` and `<module>.schema.g.dart`, and `allow_drop_tables`, to drop the tables of removed models.
* Appends a version on its own for an added table, column, index, list or soft delete, and for an added `@CreatedAt`, `@UpdatedAt` or `@Version`; stops the build and names the `@MigrationStep` to write for a change that could lose or misread rows.
* Stops the build when a history is found at a former location, such as `lib/database.schema.g.dart`, while `lib/gen/database/` holds none, and names the `git mv` to run.
* Adds the annotations `@Table`, `@PrimaryKey`, `@ColumnName`, `@Unique`, `@Indexed`, `Index`, `@References`, `@Default`, `@CreatedAt`, `@UpdatedAt`, `@Version`, `@Convert`, `@EnumAs`, `@TextLength`, `@Range`, `@Matches`, `@Searchable`, `@RenamedFrom`, `@DatabaseView`, `@SqlQuery`, `@MigrationStep` and `@Seed`.
* Adds related rows, `Ref` for a row loaded on demand, lists of models, embedded objects, link models and reverse relations with `including`.
* Adds `ColumnConverter` and `UriConverter`.
* Adds queries with `where`, `any`, `not`, `order`, `limit`, `offset`, `without`, `get`, `first`, `one`, `count` and `exists`, and `find` by key.
* Adds `join` and `leftJoin` of two or three tables (`Joined2`, `Joined3`, `Counted`), full-text `search`, `sum`, `avg`, `min`, `max`, `groupBy`, `select`, `select2`, `select3` and `page` with `TablePageRequest`.
* Adds `stream()` on every query, view and `@SqlQuery` method that answers a `Stream`, which gives the rows again after each write of a table it reads, once per run of the event loop, and only when they changed unless `isDistinct: false`.
* Adds `insert`, `insertAll`, `update`, `updateByKey`, `upsert`, `upsertAll`, `upsertBy`, `mergeBy`, `delete`, `deleteEach`, and the updates and deletes of a filtered query, answering a `WriteResult`: `Written`, or `Rejected` with a `WriteConflict`, the `fields` and the `Violation` of a rule.
* Adds soft delete with `trashed`, `restore` and `purge`, following the cascades, and rows that expire with `@Table(expiresAfter:)`.
* Adds `transaction`, synchronous, with savepoints when nested.
* Registers a DevTools extension in debug builds, with the modules, their tables, their rows and the last statements with their timings.
* Names every boolean with `is` in the affirmative: `@Table(isSoftDelete:, isWithoutRowId:)`, `@EnumAs(isByIndex:)`, `Database.initialize(isExcludedFromBackup:)`, `MemoryKeyStore(isRefusing:)`, `isDescending:` of `order`, `isDistinct:` of `stream`, `TablePage.isMoreAvailable`, and in the schemas and shapes the code generates: `ColumnSchema(isRequired:, isPrimary:, isAutoIncrement:, isUnique:, isIndexed:)`, `TableSchema(isWithoutRowId:, isUniqueAmongLive:)`, `IndexGroup(isUnique:)`, `IndexSchema.isUnique`, `RelationShape(isNullable:)` and `NodeShape(isSoftDelete:, isWithoutRowId:)`.
