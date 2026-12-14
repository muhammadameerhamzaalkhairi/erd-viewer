# Database ERD Explorer

An interactive diagram of a database, built from a single SQL script. It shows which tables exist, how they relate, and which tables each view, procedure, function and trigger reads or writes. It runs entirely on your machine.

Nothing about a particular database is built into the app: replace the SQL file, run the parser again, and the diagram follows.

## Quick start

You need [Node.js](https://nodejs.org) 22.12 or newer.

```bash
npm install
npm run parse   # reads sql/database.sql and writes src/data/schema.json
npm run dev     # then open the address it prints
```

## Use your own database

1. Export the structure of your database as one SQL script (tables, keys, views, procedures, functions, triggers).
2. Save it as `sql/database.sql`.
3. Run `npm run parse` and read the report it prints.
4. Run `npm run dev`, or reload the page if it is already running.

SQL Server, MySQL and PostgreSQL scripts are recognised automatically. Remove any real account data from the script before you share or commit it. The account names, emails and password hashes in the sample script are placeholders.

The report compares the parsed counts with a second, independent count and lists everything the parser could not resolve. Read its warnings before relying on the diagram.

## Share it as a single file

```bash
npm run build:single
```

This parses `sql/database.sql` and writes `dist/erd-explorer.html`. Copy that one file anywhere and open it by double-click: it needs no server, no internet and no installation.

The file contains your table structure and the full SQL of every view, procedure, function and trigger, so share it only with people who may see them. `npm run build` empties `dist/`, so build the single file again afterwards if you need it.

## Using the explorer

Tables are grouped into modules worked out from the foreign keys. Tables that very many others point at sit in the middle, in **Core / shared**.

| To | Do this |
| --- | --- |
| Move and zoom | Drag the background, scroll to zoom, or use the minimap |
| Look at one module | Click it under **Modules** in the left panel |
| Choose which lines are drawn | **Smart**, **All edges** or **Hover only** in the toolbar |
| See which columns a line joins | Point at the line |
| See what a table connects to | Hover it |
| Keep it highlighted and see its details | Click it |
| See what a view or procedure touches | Hover or click it in the left panel |
| Show only one table and its neighbours | Click the table, then **Focus on this table** and pick 1 to 3 levels |
| Find a table, column, view or procedure | `Ctrl+K` (`table.column` also works) |
| Fit everything on screen | `F` |
| Clear the selection, then leave focus mode | `Esc` |
| Rearrange | Drag a table. Positions are remembered in the browser; **Reset layout** recomputes the diagram |

**Smart**, the default, draws lines within a module, shows lines between modules faintly, and hides the lines of Core tables until you point at one of the tables involved.

Tables a routine reads are outlined, tables it writes are filled, and tables it reads only through a view are dashed.

## Commands

| Command | What it does |
| --- | --- |
| `npm run parse` | Builds `src/data/schema.json` from the SQL script |
| `npm run dev` | Starts the app for development |
| `npm run build` | Builds the app into `dist/` |
| `npm run build:single` | Parses, then builds the one-file version |
| `npm run preview` | Serves the built app |
| `npm test` | Runs the tests |
| `npm run lint` | Checks the code |
| `npm run layout:metrics` | Prints module sizes, line crossings and line lengths |

To parse another file without replacing the default one:

```bash
node scripts/parse-sql.js path/to/input.sql src/data/schema.json
```

`npm run build:single` always parses `sql/database.sql` again.

## Project layout

```
sql/database.sql     the only input
scripts/parse-sql.js the parser; the schema.json format is documented at its top
scripts/parser/      tokenizer, table and module parsing, dependency analysis
scripts/test/        tests
src/data/            schema.json and the lists built from it
src/components/      canvas, sidebar, detail panel, search
src/store/           view state
src/utils/           layout, highlighting and search logic
```

## Limits

- The parser reads the script as text; it does not connect to a database.
- SQL that is assembled into a string and then executed cannot be followed. The report warns where this happens.
- Selecting a procedure highlights the tables it uses itself, including through views. Tables used only by a procedure it calls are reached through the **Calls** link.
- Modules are a reading aid derived from foreign keys, not something defined in the database, so a table may not sit where you would have put it.
- Very large schemas open on part of the diagram. **Fit** shows everything, too small to read column names.
