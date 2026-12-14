// A small tokenizer is enough here: we only need to know where strings, comments
// and identifiers start and end, so that keywords inside them are never acted on.

const WORD_START = /[A-Za-z_\u0080-￿]/
const WORD_PART = /[A-Za-z0-9_$#@\u0080-￿]/

/**
 * Token: { type, value, upper, start, end, line }
 * type: word | id (quoted identifier) | string | number | var | temp | punct | sep
 * "sep" marks a batch/statement boundary: GO (T-SQL), ";" (PostgreSQL) or the
 * current DELIMITER (MySQL).
 */
export function tokenize(sql, dialect) {
  const tokens = []
  let pos = 0
  let line = 1
  let lineHasToken = false
  let delimiter = ';'

  const push = (type, value, start, startLine) => {
    tokens.push({ type, value, upper: type === 'word' ? value.toUpperCase() : '', start, end: pos, line: startLine })
    lineHasToken = true
  }
  const advanceTo = (end) => {
    for (let i = pos; i < end; i++) if (sql[i] === '\n') { line++; lineHasToken = false }
    pos = end
  }
  const endOfLine = (from) => {
    const i = sql.indexOf('\n', from)
    return i === -1 ? sql.length : i
  }
  // Reads up to the closing quote; a doubled quote is an escaped quote.
  const readQuoted = (open, close, backslashEscapes) => {
    let i = pos + open.length
    let value = ''
    while (i < sql.length) {
      if (backslashEscapes && sql[i] === '\\') { value += sql[i + 1] ?? ''; i += 2; continue }
      if (sql.startsWith(close, i)) {
        if (close.length === 1 && sql[i + 1] === close) { value += close; i += 2; continue }
        return { value, end: i + close.length }
      }
      value += sql[i++]
    }
    return { value, end: sql.length }
  }
  const quoted = (type, open, close, backslashEscapes = false) => {
    const start = pos
    const startLine = line
    const { value, end } = readQuoted(open, close, backslashEscapes)
    advanceTo(end)
    push(type, value, start, startLine)
  }

  while (pos < sql.length) {
    const c = sql[pos]
    const next = sql[pos + 1]

    if (c === '\n') { advanceTo(pos + 1); continue }
    if (/\s/.test(c) || c === '﻿') { pos++; continue }

    if (dialect === 'mysql' && delimiter !== ';' && sql.startsWith(delimiter, pos)) {
      const start = pos
      pos += delimiter.length
      push('sep', delimiter, start, line)
      continue
    }
    if ((c === '-' && next === '-') || (c === '#' && dialect === 'mysql')) { pos = endOfLine(pos); continue }
    if (c === '/' && next === '*') {
      // T-SQL and PostgreSQL allow nested block comments.
      let depth = 1
      let i = pos + 2
      while (i < sql.length && depth > 0) {
        if (sql[i] === '/' && sql[i + 1] === '*' && dialect !== 'mysql') { depth++; i += 2 }
        else if (sql[i] === '*' && sql[i + 1] === '/') { depth--; i += 2 }
        else i++
      }
      advanceTo(i)
      continue
    }

    if (c === "'") { quoted('string', "'", "'", dialect === 'mysql'); continue }
    if ((c === 'N' || c === 'n' || c === 'E' || c === 'e') && next === "'") { pos++; quoted('string', "'", "'", c.toUpperCase() === 'E'); continue }
    if (c === '"') { quoted(dialect === 'mysql' ? 'string' : 'id', '"', '"', dialect === 'mysql'); continue }
    if (c === '`') { quoted('id', '`', '`'); continue }
    if (c === '[' && dialect === 'tsql') { quoted('id', '[', ']'); continue }
    if (c === '$' && dialect === 'postgres') {
      const tag = /^\$(?:[A-Za-z_]\w*)?\$/.exec(sql.slice(pos, pos + 64))
      if (tag) { quoted('string', tag[0], tag[0]); continue }
    }

    const start = pos
    if (c === '@') {
      pos++
      while (pos < sql.length && WORD_PART.test(sql[pos])) pos++
      push('var', sql.slice(start, pos), start, line)
      continue
    }
    if (c === '#' && dialect === 'tsql') {
      pos++
      while (pos < sql.length && WORD_PART.test(sql[pos])) pos++
      push('temp', sql.slice(start, pos), start, line)
      continue
    }
    if (/[0-9]/.test(c)) {
      while (pos < sql.length && /[0-9A-Za-z_.]/.test(sql[pos])) pos++
      push('number', sql.slice(start, pos), start, line)
      continue
    }
    if (WORD_START.test(c)) {
      while (pos < sql.length && WORD_PART.test(sql[pos])) pos++
      const word = sql.slice(start, pos)
      const upper = word.toUpperCase()
      const startsLine = !lineHasToken

      if (dialect === 'tsql' && upper === 'GO' && startsLine && /^[ \t]*(\d+)?[ \t\r]*(--.*)?$/.test(sql.slice(pos, endOfLine(pos)))) {
        pos = endOfLine(pos)
        push('sep', 'GO', start, line)
        continue
      }
      if (dialect === 'mysql' && upper === 'DELIMITER' && startsLine) {
        const end = endOfLine(pos)
        delimiter = sql.slice(pos, end).trim() || ';'
        pos = end
        push('sep', 'DELIMITER', start, line)
        continue
      }
      push('word', word, start, line)
      continue
    }

    const pair = sql.slice(pos, pos + 2)
    pos += ['::', '<>', '<=', '>=', '!=', ':=', '||', '+=', '-='].includes(pair) ? 2 : 1
    const value = sql.slice(start, pos)
    const isSeparator = value === ';' && (dialect === 'postgres' || (dialect === 'mysql' && delimiter === ';'))
    push(isSeparator ? 'sep' : 'punct', value, start, line)
  }
  return tokens
}
