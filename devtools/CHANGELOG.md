## 1.0.0

* Adds `DatabaseDevToolsExtension`, the `database` tab of Flutter DevTools, shipped with `fiber_database` and turned on with `fiber_database: true` under `extensions` in `devtools_options.yaml`.
* Reads the app through the service extensions `ext.database.modules`, `ext.database.rows` and `ext.database.queries`, which the database package registers in debug mode only.
* Lists the modules of the database with their versions, their tables and the number of rows of each table, and says when the database is closed.
* Shows the rows of a table 50 at a time, with buttons to the previous and next pages and the range shown out of the total.
* Lists the last statements of the typed tables, the newest first, with their timings in microseconds, once the Statements tab turns the log on; only the text of a statement is kept, never its values.
* Refreshes the modules and the statements on demand, and shows the error of a failed call above the tabs.
