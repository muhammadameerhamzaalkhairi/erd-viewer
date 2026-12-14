// A small C# tokenizer: enough to know where comments, strings and brackets are,
// so that code inside them is never mistaken for code.

const OPERATORS = ['??=', '=>', '==', '!=', '<=', '>=', '&&', '||', '??', '?.', '++', '--', '+=', '-=', '*=', '/=', '|=', '&=', '::']
const ID_START = /[\p{L}_]/u
const ID_PART = /[\p{L}\p{N}_]/u
const ESCAPES = { n: '\n', r: '\r', t: '\t', 0: '\0' }

/**
 * Token: { type: id|str|char|num|punct, value, line, start, end }
 * Interpolated strings keep their holes as "{expression}" in value and list the
 * expressions in `holes`.
 */
export function tokenize(source) {
  const tokens = []
  let pos = 0
  let line = 1

  const advance = (end) => {
    for (; pos < end; pos++) if (source[pos] === '\n') line++
  }
  const push = (type, value, start, startLine, extra) => tokens.push({ type, value, line: startLine, start, end: pos, ...extra })
  const after = (needle, from, skip = needle.length) => {
    const at = source.indexOf(needle, from)
    return at === -1 ? source.length : at + skip
  }

  /** The string starting at `pos`, whose prefix is made of $ and @. */
  const readString = (prefix) => {
    const start = pos
    const startLine = line
    const verbatim = prefix.includes('@')
    const interpolated = prefix.includes('$')
    let i = pos + prefix.length
    let quotes = 0
    while (source[i + quotes] === '"') quotes++
    let value = ''
    const holes = []

    if (quotes >= 3) {
      // Raw string literal: ends at the same number of quotes.
      const close = '"'.repeat(quotes)
      const end = after(close, i + quotes)
      value = source.slice(i + quotes, end - quotes).trim()
      advance(end)
      return push('str', value, start, startLine, { holes })
    }

    i++
    while (i < source.length) {
      const c = source[i]
      if (verbatim && c === '"' && source[i + 1] === '"') { value += '"'; i += 2; continue }
      if (c === '"') { i++; break }
      if (!verbatim && c === '\\') { value += ESCAPES[source[i + 1]] ?? source[i + 1] ?? ''; i += 2; continue }
      if (interpolated && (c === '{' || c === '}') && source[i + 1] === c) { value += c; i += 2; continue }
      if (interpolated && c === '{') {
        let depth = 1
        let j = i + 1
        while (j < source.length && depth > 0) {
          if (source[j] === '"') { j = after('"', j + 1); continue }
          if (source[j] === '{') depth++
          if (source[j] === '}') depth--
          j++
        }
        // Drop a format or alignment suffix such as {value:N2}.
        const hole = source.slice(i + 1, j - 1).replace(/[:,][^():"?]*$/, '').trim()
        holes.push(hole)
        value += `{${hole}}`
        i = j
        continue
      }
      value += c
      i++
    }
    advance(i)
    push('str', value, start, startLine, { holes })
  }

  while (pos < source.length) {
    const c = source[pos]
    if (/\s/.test(c) || c === '﻿') { advance(pos + 1); continue }
    if (c === '/' && source[pos + 1] === '/') { advance(after('\n', pos, 0)); continue }
    if (c === '/' && source[pos + 1] === '*') { advance(after('*/', pos + 2)); continue }
    // Preprocessor lines (#region, #if) are not code.
    if (c === '#' && /(^|\n)[ \t]*$/.test(source.slice(Math.max(0, pos - 80), pos))) { advance(after('\n', pos, 0)); continue }

    const prefix = /^[$@]*(?=")/.exec(source.slice(pos, pos + 4))
    if (prefix) { readString(prefix[0]); continue }

    const start = pos
    const startLine = line
    if (c === "'") {
      let i = pos + 1
      while (i < source.length && source[i] !== "'") i += source[i] === '\\' ? 2 : 1
      const value = source.slice(pos + 1, i)
      advance(i + 1)
      push('char', value, start, startLine)
    } else if (ID_START.test(c) || (c === '@' && ID_START.test(source[pos + 1] ?? ''))) {
      let i = pos + 1
      while (i < source.length && ID_PART.test(source[i])) i++
      const value = source.slice(c === '@' ? pos + 1 : pos, i)
      advance(i)
      push('id', value, start, startLine)
    } else if (/\d/.test(c)) {
      const number = /^\d[\d_]*(\.\d+)?([eE][+-]?\d+)?[A-Za-z]*/.exec(source.slice(pos, pos + 40))[0]
      advance(pos + number.length)
      push('num', number, start, startLine)
    } else {
      const operator = OPERATORS.find((op) => source.startsWith(op, pos)) ?? c
      advance(pos + operator.length)
      push('punct', operator, start, startLine)
    }
  }
  return tokens
}
