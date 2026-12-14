// Reads the header of a view, procedure, function or trigger: its name, its
// parameters and where the body starts.
import { closingParen, isName, isPunct, isWord, readName, sourceText, splitByComma, wordsAt } from './cursor.js'

const KINDS = { VIEW: 'view', PROCEDURE: 'procedure', PROC: 'procedure', FUNCTION: 'function', TRIGGER: 'trigger' }

/** If a module definition starts at i, returns { kind, nameAt }. */
export function moduleAt(tokens, i) {
  if (!isWord(tokens[i], 'CREATE', 'ALTER')) return null
  let j = i + 1
  if (wordsAt(tokens, j, 'OR', 'ALTER') || wordsAt(tokens, j, 'OR', 'REPLACE')) j += 2
  // Skips MySQL/PostgreSQL modifiers such as DEFINER=user@host, TEMP or MATERIALIZED.
  for (let skipped = 0; skipped < 12 && tokens[j]; skipped++, j++) {
    const token = tokens[j]
    if (isWord(token, ...Object.keys(KINDS))) {
      let nameAt = j + 1
      if (wordsAt(tokens, nameAt, 'IF', 'NOT', 'EXISTS')) nameAt += 3
      return { kind: KINDS[token.upper], nameAt }
    }
    if (isWord(token, 'TABLE', 'INDEX', 'DATABASE', 'SCHEMA', 'ROLE', 'USER', 'TYPE', 'SEQUENCE')) return null
  }
  return null
}

function readParameter(sql, part) {
  let i = 0
  let direction = 'in'
  if (isWord(part[i], 'IN', 'OUT', 'INOUT', 'VARIADIC') && part.length > 2) direction = part[i++].upper.toLowerCase()
  const name = part[i++].value
  if (isWord(part[i], 'AS')) i++
  const typeStart = i
  while (i < part.length && !isWord(part[i], 'DEFAULT', 'OUTPUT', 'OUT', 'READONLY', 'NULL', 'NOT') && !isPunct(part[i], '=') && !isPunct(part[i], ':=')) {
    i = isPunct(part[i], '(') ? closingParen(part, i) + 1 : i + 1
  }
  const type = sourceText(sql, part.slice(typeStart, i))
  const rest = part.slice(i)
  if (rest.some((t) => isWord(t, 'OUTPUT', 'OUT'))) direction = 'out'
  const equals = rest.findIndex((t) => isWord(t, 'DEFAULT') || isPunct(t, '=') || isPunct(t, ':='))
  const value = equals === -1 ? [] : rest.slice(equals + 1).filter((t) => !isWord(t, 'OUTPUT', 'OUT', 'READONLY'))
  return { name, type, direction, default: value.length ? sourceText(sql, value) : null }
}

const readParameterList = (sql, tokens, from, to) => splitByComma(tokens, from, to).map((part) => readParameter(sql, part))

/** First depth-0 token at or after i for which test() is true. */
function findAtDepth0(tokens, i, test) {
  let depth = 0
  for (; i < tokens.length; i++) {
    if (isPunct(tokens[i], '(')) depth++
    else if (isPunct(tokens[i], ')')) depth--
    else if (depth === 0 && test(tokens[i], i)) return i
  }
  return -1
}

const isBodyAs = (tokens) => (token, i) => isWord(token, 'AS') && !isWord(tokens[i - 1], 'EXECUTE', 'EXEC') && tokens[i - 1]?.type !== 'var'

function triggerHeader(tokens, from, dialect) {
  const events = []
  let onTable = null
  let timing = 'AFTER'
  let bodyAt = tokens.length
  for (let i = from; i < tokens.length; i++) {
    const token = tokens[i]
    if (isWord(token, 'ON') && !onTable) { onTable = readName(tokens, i + 1); i = onTable.end - 1 }
    else if (isWord(token, 'BEFORE', 'AFTER')) timing = token.upper
    else if (wordsAt(tokens, i, 'INSTEAD', 'OF')) timing = 'INSTEAD OF'
    else if (isWord(token, 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')) events.push(token.upper)
    else if (dialect === 'tsql' && isBodyAs(tokens)(token, i)) { bodyAt = i + 1; break }
    else if (dialect !== 'tsql' && isWord(token, 'BEGIN', 'EXECUTE', 'SET')) { bodyAt = i; break }
  }
  return { onTable, timing, events, parameters: [], bodyAt }
}

/** tokens start at CREATE/ALTER and cover the whole definition. */
export function readHeader(sql, tokens, { kind, nameAt }, dialect) {
  const name = readName(tokens, nameAt)
  if (!name) return null
  let i = name.end
  if (kind === 'trigger') return { name, ...triggerHeader(tokens, i, dialect) }

  if (kind === 'view') {
    const as = findAtDepth0(tokens, i, isBodyAs(tokens))
    return { name, parameters: [], bodyAt: as === -1 ? i : as + 1 }
  }

  let parameters = []
  if (isPunct(tokens[i], '(')) {
    const close = closingParen(tokens, i)
    parameters = readParameterList(sql, tokens, i + 1, close)
    i = close + 1
  } else if (tokens[i]?.type === 'var') {
    // T-SQL allows parameters without parentheses, ending at AS / WITH.
    const stop = findAtDepth0(tokens, i, (token, n) => isBodyAs(tokens)(token, n) || isWord(token, 'WITH', 'FOR'))
    const end = stop === -1 ? tokens.length : stop
    parameters = readParameterList(sql, tokens, i, end)
    i = end
  }

  const extra = {}
  if (isWord(tokens[i], 'RETURNS') && isName(tokens[i + 1])) extra.returns = tokens[i + 1].value
  const marker = findAtDepth0(tokens, i, (token, n) => isBodyAs(tokens)(token, n) || (dialect !== 'tsql' && isWord(token, 'BEGIN')))
  let bodyAt = marker === -1 ? i : marker + (isWord(tokens[marker], 'AS') ? 1 : 0)
  return { name, parameters, bodyAt, ...extra }
}
