// Works out which tables a view/procedure/function/trigger reads and writes, and
// which other objects it uses.
import { closingParen, isName, isPunct, isWord, readName } from './cursor.js'

// Words that can follow a table name and therefore are not an alias.
const NOT_ALIAS = new Set([
  'AS', 'WHERE', 'ON', 'JOIN', 'INNER', 'LEFT', 'RIGHT', 'FULL', 'CROSS', 'OUTER', 'APPLY', 'GROUP', 'ORDER', 'HAVING',
  'UNION', 'EXCEPT', 'INTERSECT', 'SET', 'VALUES', 'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'MERGE', 'WITH', 'OPTION',
  'FOR', 'OUTPUT', 'INTO', 'USING', 'WHEN', 'THEN', 'END', 'BEGIN', 'IF', 'ELSE', 'DECLARE', 'EXEC', 'EXECUTE',
  'RETURN', 'LIMIT', 'OFFSET', 'PIVOT', 'UNPIVOT', 'NATURAL', 'STRAIGHT_JOIN', 'DEFAULT', 'PRINT', 'THROW',
  'RAISERROR', 'WHILE', 'CLOSE', 'OPEN', 'FETCH', 'DEALLOCATE', 'COMMIT', 'ROLLBACK', 'DROP', 'CREATE', 'ALTER',
  'TRUNCATE', 'GO', 'LOOP', 'RETURNING', 'WINDOW', 'FROM', 'BREAK', 'CONTINUE', 'SAVE', 'GOTO', 'WAITFOR',
])
const SYSTEM_SCHEMAS = new Set(['sys', 'information_schema', 'pg_catalog', 'mysql', 'msdb', 'master', 'tempdb'])
const PSEUDO_TABLES = new Set(['inserted', 'deleted', 'new', 'old', 'dual', 'excluded'])
// Inside these functions FROM is part of the syntax, not a table source.
const FROM_FUNCTIONS = new Set(['EXTRACT', 'TRIM', 'SUBSTRING', 'OVERLAY'])

const lower = (value) => value.toLowerCase()

/** Skips "[AS] alias [(cols)] [WITH (hints)]" and returns the alias. */
function readAlias(tokens, i) {
  let alias = null
  if (isWord(tokens[i], 'AS')) i++
  if (isName(tokens[i]) && !(tokens[i].type === 'word' && NOT_ALIAS.has(tokens[i].upper))) alias = tokens[i++].value
  if (isWord(tokens[i], 'WITH') && isPunct(tokens[i + 1], '(')) i = closingParen(tokens, i + 1) + 1
  else if (alias && isPunct(tokens[i], '(')) i = closingParen(tokens, i) + 1
  return { alias, end: i }
}

/** Names introduced by WITH x AS (...), y AS (...). */
function findCteNames(tokens) {
  const names = new Set()
  for (let i = 0; i < tokens.length; i++) {
    if (!isWord(tokens[i], 'WITH')) continue
    let j = i + 1
    if (isWord(tokens[j], 'RECURSIVE')) j++
    while (isName(tokens[j])) {
      const name = tokens[j].value
      let k = j + 1
      if (isPunct(tokens[k], '(')) k = closingParen(tokens, k) + 1
      if (!isWord(tokens[k], 'AS') || !isPunct(tokens[k + 1], '(')) break
      names.add(lower(name))
      const close = closingParen(tokens, k + 1)
      if (!isPunct(tokens[close + 1], ',')) break
      j = close + 2
    }
  }
  return names
}

/** For each token, the function name of the nearest enclosing "(". */
function enclosingFunctions(tokens) {
  const stack = []
  return tokens.map((token, i) => {
    if (isPunct(token, '(')) stack.push(tokens[i - 1]?.upper ?? '')
    else if (isPunct(token, ')')) stack.pop()
    return stack.at(-1) ?? ''
  })
}

/**
 * catalog: { table(name), view(name), procedure(name), function(name) } each
 * returning an id or null.
 */
export function analyze(tokens, catalog, warn, owner) {
  const found = { reads: new Set(), writes: new Set(), usesViews: new Set(), writesViews: new Set(), calls: new Set() }
  const ctes = findCteNames(tokens)
  const enclosing = enclosingFunctions(tokens)
  // Source positions already counted as a write target, so they are not also a read.
  const consumed = new Set()

  const isCte = (name) => !name.schema && ctes.has(lower(name.name))
  const isIgnored = (name) =>
    (name.schema && SYSTEM_SCHEMAS.has(lower(name.schema))) || (!name.schema && PSEUDO_TABLES.has(lower(name.name)))

  const record = (name, access, line) => {
    const table = catalog.table(name)
    if (table) return found[access].add(table)
    const view = catalog.view(name)
    if (view) return found[access === 'reads' ? 'usesViews' : 'writesViews'].add(view)
    const fn = catalog.function(name)
    if (fn) return found.calls.add(fn)
    warn('unresolved-reference', `${access === 'reads' ? 'Reads' : 'Writes'} "${name.parts.join('.')}", which is not a known table or view`, line, owner)
  }

  /** One entry of a FROM list. Returns the index after it. */
  const source = (i) => {
    const token = tokens[i]
    if (!token) return i
    if (isPunct(token, '(')) return readAlias(tokens, closingParen(tokens, i) + 1).end
    if (token.type === 'var' || token.type === 'temp') {
      const after = isPunct(tokens[i + 1], '(') ? closingParen(tokens, i + 1) + 1 : i + 1
      return readAlias(tokens, after).end
    }
    const name = readName(tokens, i)
    if (!name) return i
    // Table-valued function such as OPENJSON(...) or dbo.fn_x(...).
    if (isPunct(tokens[name.end], '(')) {
      const fn = catalog.function(name)
      if (fn) found.calls.add(fn)
      let end = closingParen(tokens, name.end) + 1
      if (isWord(tokens[end], 'WITH') && isPunct(tokens[end + 1], '(')) end = closingParen(tokens, end + 1) + 1
      return readAlias(tokens, end).end
    }
    if (!consumed.has(i) && !isCte(name) && !isIgnored(name)) record(name, 'reads', token.line)
    return readAlias(tokens, name.end).end
  }

  const sourceList = (i) => {
    let j = source(i)
    while (isPunct(tokens[j], ',') && j > i) j = source(j + 1)
  }

  /**
   * UPDATE x / DELETE x may name an alias declared later in the FROM clause.
   * Returns the position of the table the alias stands for.
   */
  const resolveAlias = (alias, from) => {
    let depth = 0
    for (let i = from; i < tokens.length; i++) {
      if (isPunct(tokens[i], '(')) depth++
      else if (isPunct(tokens[i], ')')) depth--
      else if (isPunct(tokens[i], ';') && depth === 0) break
      else if (depth === 0 && isWord(tokens[i], 'FROM', 'JOIN')) {
        const at = i + 1
        const temp = tokens[at]?.type === 'temp' || tokens[at]?.type === 'var'
        const name = temp ? { end: at + 1, parts: [tokens[at].value] } : readName(tokens, at)
        if (!name) continue
        const declared = readAlias(tokens, name.end).alias
        if (declared && lower(declared) === lower(alias)) return { at, name: temp ? null : name }
      }
    }
    return null
  }

  const write = (i) => {
    const token = tokens[i]
    if (!token || token.type === 'var' || token.type === 'temp') return
    const name = readName(tokens, i)
    if (!name) return
    consumed.add(i)
    if (name.parts.length === 1) {
      const aliased = resolveAlias(name.name, name.end)
      if (aliased) {
        consumed.add(aliased.at)
        if (aliased.name && !isCte(aliased.name)) record(aliased.name, 'writes', token.line)
        return
      }
    }
    if (isCte(name)) return warn('write-through-cte', `Writes through the CTE "${name.name}"; the target table is not resolved`, token.line, owner)
    if (!isIgnored(name)) record(name, 'writes', token.line)
  }

  const callProcedure = (i) => {
    let j = i + 1
    if (tokens[j]?.type === 'var' && isPunct(tokens[j + 1], '=')) j += 2
    if (isPunct(tokens[j], '(') || tokens[j]?.type === 'var') {
      return warn('dynamic-sql', 'Runs dynamic SQL, so some table usage may be missing', tokens[i].line, owner)
    }
    const name = readName(tokens, j)
    if (!name || isWord(tokens[j], 'AS', 'ON', 'FUNCTION', 'PROCEDURE')) return
    const id = catalog.procedure(name) ?? catalog.function(name)
    if (id) return found.calls.add(id)
    if (/^sp_executesql$/i.test(name.name)) return warn('dynamic-sql', 'Runs dynamic SQL, so some table usage may be missing', tokens[i].line, owner)
    if (!isIgnored(name) && !/^(sp|xp)_/i.test(name.name)) {
      warn('unknown-procedure', `Calls "${name.parts.join('.')}", which is not defined in this file`, tokens[i].line, owner)
    }
  }

  // Writes first, so their targets are known before FROM clauses are read.
  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i]
    const previous = tokens[i - 1]
    if (isWord(token, 'INSERT', 'REPLACE') && !isPunct(tokens[i + 1], '(')) {
      let j = i + 1
      while (isWord(tokens[j], 'IGNORE', 'LOW_PRIORITY')) j++
      if (isWord(tokens[j], 'TOP')) j = closingParen(tokens, j + 1) + 1
      if (isWord(tokens[j], 'INTO')) write(j + 1)
      else if (token.upper === 'INSERT' && !isWord(tokens[j], 'VALUES', 'SELECT', 'DEFAULT', 'SET')) write(j)
    } else if (isWord(token, 'UPDATE') && !isWord(previous, 'THEN', 'ON', 'FOR', 'KEY', 'AFTER', 'BEFORE', 'OF')) {
      let j = i + 1
      if (isWord(tokens[j], 'TOP')) j = closingParen(tokens, j + 1) + 1
      if (isWord(tokens[j], 'ONLY')) j++
      if (!isPunct(tokens[j], '(') && !isWord(tokens[j], 'SET', 'STATISTICS')) write(j)
    } else if (isWord(token, 'DELETE') && !isWord(previous, 'THEN', 'ON', 'AFTER', 'BEFORE', 'OF')) {
      let j = i + 1
      if (isWord(tokens[j], 'TOP')) j = closingParen(tokens, j + 1) + 1
      if (isWord(tokens[j], 'FROM')) j++
      write(j)
    } else if (isWord(token, 'MERGE')) write(isWord(tokens[i + 1], 'INTO') ? i + 2 : i + 1)
    else if (isWord(token, 'TRUNCATE') && isWord(tokens[i + 1], 'TABLE')) write(i + 2)
    else if (isWord(token, 'INTO') && !isWord(previous, 'INSERT', 'MERGE', 'IGNORE', 'REPLACE')) {
      // SELECT ... INTO creates a table; "INTO @x" and "INTO variable" do not.
      const name = readName(tokens, i + 1)
      if (name && catalog.table(name)) write(i + 1)
    }
  }

  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i]
    if (isWord(token, 'FROM')) {
      const skip = isWord(tokens[i - 1], 'NEXT', 'PRIOR', 'FIRST', 'LAST', 'FETCH', 'DISTINCT') || FROM_FUNCTIONS.has(enclosing[i])
      if (!skip) sourceList(i + 1)
    } else if (isWord(token, 'JOIN', 'APPLY')) source(i + 1)
    else if (isWord(token, 'USING') && !isPunct(tokens[i + 1], '(')) source(i + 1)
    else if (isWord(token, 'EXEC', 'EXECUTE', 'CALL', 'PERFORM') && !isWord(tokens[i + 1], 'AS', 'ON')) callProcedure(i)
    else if (isName(token) && isPunct(tokens[i + 1], '.')) {
      // Scalar function call written as schema.fn_name(...)
      const name = readName(tokens, i)
      if (isPunct(tokens[name.end], '(')) {
        const fn = catalog.function(name)
        if (fn) found.calls.add(fn)
        i = name.end - 1
      }
    } else if (isName(token) && isPunct(tokens[i + 1], '(')) {
      const fn = catalog.function({ name: token.value, schema: null, parts: [token.value] })
      if (fn) found.calls.add(fn)
    }
  }

  found.calls.delete(owner)
  return Object.fromEntries(Object.entries(found).map(([key, set]) => [key, [...set].sort()]))
}
