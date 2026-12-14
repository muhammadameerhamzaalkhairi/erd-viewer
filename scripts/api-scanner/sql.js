// Stored procedure calls and SQL text, checked against schema.json.
import { analyze } from '../parser/dependencies.js'
import { tokenize } from '../parser/tokenizer.js'

const PROCEDURE_NAME = /^\s*(\[?dbo\]?\.)?\[?[A-Za-z_]\w*\]?\s*$/i
const STARTS_LIKE_SQL = /^\s*(SELECT\b[\s\S]*\b(FROM|AS)\b|INSERT\s+(INTO\s+)?[\w.[]|UPDATE\s+[\w.[\]]+\s+SET\b|DELETE\s+(FROM\s+)?[\w.[\]]+|MERGE\s|WITH\s+\w+\s+AS\b|EXEC(UTE)?\s|IF\s+(NOT\s+)?EXISTS\b|TRUNCATE\s+TABLE\b|DECLARE\s+@)/i
const UPPERCASE = /^\s*(SELECT|INSERT|UPDATE|DELETE|MERGE|WITH|EXEC|EXECUTE|IF|TRUNCATE|DECLARE)\b/

export const looksLikeSql = (text, executed) => STARTS_LIKE_SQL.test(text) && (executed || UPPERCASE.test(text))

export function procedureQuery(names, id, sql) {
  const { reads, writes } = names.closure(id)
  const parameters = names.routine(id)?.parameters ?? null
  return {
    kind: 'storedProcedure',
    procedure: id,
    sql: sql ?? `EXEC ${id}${parameters?.length ? ` ${parameters.map((p) => p.name).join(', ')}` : ''}`,
    reads,
    writes,
    views: [],
    confidence: 'exact',
  }
}

/** The procedure a bare string names, or null. */
export const namedProcedure = (names, text) => (PROCEDURE_NAME.test(text) ? names.procedure(text.trim().replace(/[[\]]/g, '')) : null)

/** Queries in a piece of SQL text: one per EXEC'd procedure, or one raw query. */
export function sqlQueries(names, text, warn) {
  const catalog = {
    table: (name) => names.table(name.name),
    view: (name) => names.view(name.name),
    procedure: (name) => names.procedure(name.name),
    function: (name) => names.function(name.name),
  }
  const found = analyze(tokenize(text, 'tsql'), catalog, (code, message) => warn(code, message), null)
  const procedures = [...found.calls].filter((id) => names.procedure(id))
  if (procedures.length && /^\s*EXEC/i.test(text)) return procedures.map((id) => procedureQuery(names, id, text.trim()))

  const reads = new Set(found.reads)
  for (const view of found.usesViews) names.closure(view).reads.forEach((t) => reads.add(t))
  for (const id of found.calls) {
    const closure = names.closure(id)
    closure.reads.forEach((t) => reads.add(t))
    closure.writes.forEach((t) => found.writes.add(t))
  }
  return [{
    kind: 'rawSql',
    sql: text.trim(),
    reads: [...reads],
    writes: [...found.writes],
    views: [...found.usesViews, ...found.writesViews],
    confidence: 'exact',
  }]
}
