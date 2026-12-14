# Database ERD Explorer

## 1. Mission
Build an interactive, offline-capable ERD explorer in this repository. The only input is the SQL file at `sql/database.sql`. Read and analyze that file yourself. Nothing about the schema (table names, table counts, column names, business domain) may be hardcoded anywhere. If the SQL file is replaced with a different database, the app must work again after re-running the parser.

The tool will be used in a live demo to explain a database to people who do not know it. Clarity is the top priority: someone seeing it for the first time should understand which tables exist, how they relate, and where each view and procedure gets its data.

## 2. Stack (already installed)
- Vite + React, plain JavaScript (no TypeScript)
- @xyflow/react (canvas), elkjs (auto layout), zustand (state), lucide-react (icons), node-sql-parser (helper only)
- Install anything else only if truly needed, and tell me why first.

## 3. Working method
Always work in phases. At the end of each phase: run it, verify it, print a short summary of what works, then stop and wait for my approval before the next phase. Start in plan mode and show me the plan first.

- Phase 1: Parser, `schema.json`, validation report
- Phase 2: Canvas, table nodes, relationship edges, auto layout
- Phase 3: Left sidebar (Tables / Views / Procedures / Functions / Triggers)
- Phase 4: Hover, selection, highlighting, detail panel
- Phase 5: Search, polish, performance
- Phase 6: Standalone single-file HTML export

## 4. Phase 1: Parser (`scripts/parse-sql.js`)
Do not eyeball the SQL. Write a Node script that reads `sql/database.sql` and writes `src/data/schema.json`. Expose it as `npm run parse`.

Requirements:
- Auto-detect the dialect (MySQL, SQL Server/T-SQL, PostgreSQL) from the syntax in the file and print which one was detected. Handle dialect differences: `[brackets]`, backticks, `"quotes"`, `GO` batch separators, `DELIMITER` blocks, `CREATE OR ALTER`, `IF NOT EXISTS`, schema prefixes like `dbo.`, comments (`--` and `/* */`), and string literals that contain SQL keywords.
- Extract for every table: name, schema (if any), columns (name, data type, nullable, default, identity/auto-increment), primary key (including composite), unique constraints, and foreign keys (including composite FKs).
- Foreign keys must be captured from both inline definitions and `ALTER TABLE ... ADD CONSTRAINT ... FOREIGN KEY`. Store: constraint name, source table + columns, target table + columns, ON DELETE / ON UPDATE actions, and the cardinality (1:1 if the FK columns are unique/PK, otherwise 1:N).
- Extract views, stored procedures, functions and triggers: name, parameters, full original SQL text, and a plain-language one-line summary generated from simple rules (for example "Reads from 3 tables, writes to 1").
- Dependency analysis for every view/procedure/function/trigger: detect which tables it READS (FROM, JOIN) and which it WRITES (INSERT INTO, UPDATE, DELETE FROM, MERGE, TRUNCATE). Resolve aliases, ignore CTE names and temp tables (`#temp`, `@table`) as real tables but handle CTEs correctly. Also detect when a procedure calls another procedure or view and record that as a dependency edge.
- Per-table reverse index: for each table, which views/procedures read it and which write it.
- If the parser cannot fully resolve something, record it in a `warnings` array instead of silently dropping it.
- Print a validation report at the end: counts of tables, columns, PKs, FKs, views, procedures, functions, triggers, plus the warnings list, plus any table with zero relationships. Cross-check the counts by a second independent method (for example, count `CREATE TABLE` statements with a simple scan) and flag mismatches.
- Keep `schema.json` shape stable and documented in a comment at the top of the parser.

## 5. Phase 2: Canvas
- Full-screen canvas on the right, behaving like a Figma / design-tool workspace: infinite pan, smooth zoom, scroll-to-zoom, drag to pan, fit-to-screen button, zoom controls, and a minimap.
- Every table is a node (card) showing: table name as header, column list with a small marker for PK and FK, data type in muted text. For tables with many columns, show PK/FK columns first and collapse the rest behind a "show all columns" toggle so cards stay compact.
- Every foreign key is an edge from the FK column to the referenced table, with a clear relationship marker (crow's-foot or 1 / N labels). Edges must be thin and subtle, with orthogonal or smooth-step routing.
- Auto layout with elkjs (layered algorithm, left-to-right or top-down, whichever gives fewer crossings). Group tightly related tables close together. Avoid overlaps completely. Layout runs once on load, in a way that does not freeze the UI.
- Nodes must be draggable. Dragged positions are remembered in localStorage and a "Reset layout" button restores the auto layout.
- Must stay smooth with 100+ tables: memoize node components, use `onlyRenderVisibleElements`, avoid re-rendering all nodes on hover (hover state must be derived cheaply, not by re-creating the node array).

## 6. Phase 3: Left sidebar
- Fixed-width left panel, collapsible, resizable if easy.
- VS Code explorer style: collapsible folders "Tables", "Views", "Procedures", "Functions", "Triggers", each with an item count. Items listed alphabetically. Chevron icons rotate on expand.
- A search box at the top that filters all folders live.
- Clicking a table: select it, pan and zoom the canvas to center it.
- Clicking a view/procedure/function/trigger: open a detail panel (see Phase 4) showing its full SQL with syntax highlighting and read-only display, and highlight on the canvas every table it reads or writes.

## 7. Phase 4: Interaction and detail panel
- Hovering a table node: highlight that table and all directly related tables (via FK in either direction) and their connecting edges in light gray / white. Everything else is dimmed to low opacity.
- Hovering a procedure/view in the sidebar: highlight all tables it touches. Use two visually distinct styles for READS vs WRITES (for example outline vs filled marker), with a small legend.
- Clicking a node or sidebar item locks the highlight until the user clicks empty canvas or presses Esc.
- Detail panel (right side or bottom, collapsible) for the selected item:
  - Table: columns, keys, incoming and outgoing relationships, and a list of views/procedures that read or write it (clickable).
  - View/procedure/function/trigger: plain-language summary, parameters, tables read, tables written, and the full SQL.
- A "Copy SQL" button for code blocks.
- Optional but valuable: a "Focus mode" that shows only the selected table plus its N-level neighbors (N adjustable 1-3) and hides the rest.

## 8. Phase 5: Polish
- Global search (Ctrl+K) across tables, columns, views, procedures.
- Keyboard shortcuts: Esc clears selection, F fits view.
- Empty and error states (for example if `schema.json` is missing, show a clear message telling me to run `npm run parse`).
- Loading state while layout is computed.

## 9. Phase 6: Standalone export
- Provide `npm run build:single` that outputs one self-contained `dist/erd-explorer.html` that opens by double-click with no server and no internet (inline JS, CSS, fonts, and the schema data; use `vite-plugin-singlefile` or equivalent). Fonts must be bundled locally, not loaded from a CDN.
- Verify the file works from `file://`.

## 10. Visual design (strict)
The result must look like a calm, professional developer tool made by a human designer, not like a generic AI-generated dashboard. Use the installed UI/UX skills (ui-ux-pro-max, design-system, ui-styling) for design decisions.
- Canvas background: pure black (#000) or very near black. Subtle dot grid is allowed, very faint.
- Table cards: flat light gray surface (around #d4d4d8 to #e4e4e7), dark text, 1px border, small radius (4-6px), no shadows heavier than a hairline. Header row slightly darker gray.
- Sidebar and panels: dark neutral gray (around #111-#18181b) with light gray text, 1px borders.
- Edges: thin (1px), muted gray. Highlighted edges: white or light gray, slightly thicker. Dimmed items: about 20-25% opacity.
- Single neutral palette. At most ONE restrained accent color, used only for READS/WRITES markers and selection. No purple, no blue-violet gradients.
- Forbidden: gradients, glassmorphism, glow effects, neon, emoji, decorative illustrations, bouncy animations, excessive rounded corners, oversized padding.
- Fonts: Inter for UI, JetBrains Mono for code, column names and types. Bundle them locally.
- Typography hierarchy, spacing and alignment must be consistent on a 4px grid. Transitions only for opacity and color, 120-180ms.
- Icons from lucide-react only, small and consistent stroke width.
- Accessibility basics: sufficient text contrast, visible focus states, keyboard-reachable sidebar.

## 11. Code rules
- Prefer simple, readable logic over clever abstractions. No over-engineering.
- Small focused files: `src/components`, `src/store`, `src/utils`, `src/data`.
- Short comments explaining why, not what.
- Complete working files, never partial snippets with "rest of code here".
- Do not modify files outside this project folder. Do not delete `sql/database.sql`.
- Never invent schema details. If something is ambiguous in the SQL, put it in the warnings list and tell me.

## 12. Definition of done
- `npm run parse` prints a correct validation report with zero silent drops.
- `npm run dev` shows the full ERD, readable at fit-to-screen and at deep zoom.
- Every FK in the SQL appears as an edge. Every view/procedure appears in the sidebar with correct read/write tables.
- Hover and click behaviors work as described, smoothly.
- `npm run build:single` produces a working offline HTML file.
- At the end of each phase, give me a short list of what to test manually.

## 13. API Explorer
Explains an ASP.NET Core backend: which endpoint calls which service or repository, and which tables and stored procedures are touched.

- **Read-only backend.** Never edit, create, move or delete anything in the backend folder, and never run `dotnet build`, `dotnet run` or `dotnet ef` there. Only its `.cs` files are read.
- **Generic.** Never hardcode controller, service, table or procedure names. Everything is derived from the code and `schema.json`.
- **Config.** `erd.config.json` (committed placeholder) and `erd.config.local.json` (gitignored, real `backendPath`), with optional `include` / `exclude` globs.
- **Scan.** `npm run parse`, then `npm run scan:api`, writes `src/data/api.json`. The app works without that file.
- **Privacy.** `api.json` and the single-file export hold backend code. `api.json` is gitignored; never commit it, and ask before any push.
- **Honesty.** SQL worked out from LINQ is always labelled "Approximate SQL generated from LINQ". Anything unresolved goes into `warnings`.
- **Code.** Scanner: `scripts/scan-api.js` and `scripts/api-scanner/`. UI: `src/data/apiCatalog.js`, `src/data/apiUsage.js`, `src/utils/flowLayout.js` and the endpoint components in `src/components/`. Tests: `scripts/test/api-*.test.js`.

