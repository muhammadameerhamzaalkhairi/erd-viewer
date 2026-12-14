// A second, deliberately simple way of counting, using regular expressions only.
// It shares no logic with the tokenizer, so a bug there shows up as a mismatch.

const NAME = String.raw`(?:[\[\`"]?\w+[\]\`"]?\s*\.\s*)*[\[\`"]?([#@]?\w+)[\]\`"]?`

const clean = (sql) =>
  sql.replace(/\/\*[\s\S]*?\*\/|--[^\n]*|'(?:[^']|'')*'/g, (match) => (match[0] === "'" ? "''" : ' '))

const uniqueNames = (code, pattern) =>
  new Set([...code.matchAll(pattern)].map((m) => m[1].toLowerCase()).filter((name) => !/^[#@]/.test(name)))

/** Text inside the parentheses that start at `open`. */
function parenBody(code, open) {
  let depth = 0
  for (let i = open; i < code.length; i++) {
    if (code[i] === '(') depth++
    else if (code[i] === ')' && --depth === 0) return code.slice(open + 1, i)
  }
  return ''
}

function topLevelItems(body) {
  const items = ['']
  let depth = 0
  for (const char of body) {
    if (char === '(') depth++
    if (char === ')') depth--
    if (char === ',' && depth === 0) items.push('')
    else items[items.length - 1] += char
  }
  return items.map((item) => item.trim()).filter(Boolean)
}

export function crossCheck(sql) {
  const code = clean(sql.replace(/\r\n?/g, '\n'))
  const moduleCount = (kinds) =>
    uniqueNames(code, new RegExp(String.raw`\b(?:CREATE|ALTER)\s+(?:OR\s+(?:ALTER|REPLACE)\s+)?(?:${kinds})\s+(?:IF\s+NOT\s+EXISTS\s+)?${NAME}`, 'gi')).size

  const tables = new Set()
  let columns = 0
  let primaryKeys = 0
  const createTable = new RegExp(String.raw`\bCREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?${NAME}\s*(?=\()`, 'gi')
  for (const match of code.matchAll(createTable)) {
    const name = match[1].toLowerCase()
    if (/^[#@]/.test(name) || tables.has(name)) continue
    tables.add(name)
    const body = parenBody(code, match.index + match[0].length)
    columns += topLevelItems(body).filter((item) => !/^(CONSTRAINT|PRIMARY|UNIQUE|FOREIGN|CHECK|KEY|INDEX)\b/i.test(item)).length
    primaryKeys += /\bPRIMARY\s+KEY\b/i.test(body) ? 1 : 0
  }
  // Columns and primary keys added afterwards.
  const added = new RegExp(String.raw`\bALTER\s+TABLE\s+${NAME}\s+ADD\s+([^;]*)`, 'gi')
  for (const match of code.matchAll(added)) {
    columns += topLevelItems(match[2]).filter((item) => !/^(CONSTRAINT|PRIMARY|UNIQUE|FOREIGN|CHECK|KEY|INDEX|DEFAULT)\b/i.test(item)).length
    primaryKeys += /\bPRIMARY\s+KEY\b/i.test(match[2]) ? 1 : 0
  }

  const foreignKeyNames = uniqueNames(code, /\bCONSTRAINT\s+[[`"]?(\w+)[\]`"]?\s+(?:FOREIGN\s+KEY|REFERENCES)\b/gi)
  const droppedForeignKeys = [...uniqueNames(code, /\bDROP\s+(?:CONSTRAINT|FOREIGN\s+KEY)\s+(?:IF\s+EXISTS\s+)?[[`"]?(\w+)/gi)]
    .filter((name) => foreignKeyNames.has(name)).length
  const references = code.match(/\bREFERENCES\s+[\w[`"]/gi)?.length ?? 0

  return {
    tables: tables.size,
    columns,
    primaryKeys,
    foreignKeys: references - droppedForeignKeys,
    views: moduleCount('VIEW'),
    procedures: moduleCount('PROCEDURE|PROC'),
    functions: moduleCount('FUNCTION'),
    triggers: moduleCount('TRIGGER'),
  }
}

/**
 * Every "schema.TABLE" written in a module body should appear in its reads or
 * writes. Anything that does not was probably missed by the analyzer.
 */
export function findMissedReferences(result) {
  const byName = new Map(result.tables.map((table) => [table.id.toLowerCase(), table.id]))
  const missed = []
  for (const module of [...result.views, ...result.procedures, ...result.functions, ...result.triggers]) {
    const code = clean(module.sql).replace(/[[\]`"]/g, '')
    const accounted = new Set([...module.reads, ...module.writes, module.onTable])
    const mentioned = new Set([...code.matchAll(/\b\w+\.\w+\b/g)].map((m) => byName.get(m[0].toLowerCase())).filter(Boolean))
    for (const table of mentioned) if (!accounted.has(table)) missed.push({ module: module.id, table })
  }
  return missed
}
