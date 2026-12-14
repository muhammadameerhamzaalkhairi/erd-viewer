// Helpers for walking a token list.

export const isName = (token) => !!token && (token.type === 'word' || token.type === 'id')
export const isPunct = (token, value) => !!token && token.type === 'punct' && token.value === value
export const isWord = (token, ...words) => !!token && token.type === 'word' && words.includes(token.upper)

/** True when the upper-cased words appear one after another starting at i. */
export const wordsAt = (tokens, i, ...words) => words.every((word, n) => isWord(tokens[i + n], word))

/** Index of the ")" closing the "(" at open (or the last token if unbalanced). */
export function closingParen(tokens, open) {
  let depth = 0
  for (let i = open; i < tokens.length; i++) {
    if (isPunct(tokens[i], '(')) depth++
    else if (isPunct(tokens[i], ')') && --depth === 0) return i
  }
  return tokens.length - 1
}

/** Splits tokens[from, to) on commas that are not inside parentheses. */
export function splitByComma(tokens, from, to) {
  const parts = []
  let depth = 0
  let start = from
  for (let i = from; i < to; i++) {
    if (isPunct(tokens[i], '(')) depth++
    else if (isPunct(tokens[i], ')')) depth--
    else if (depth === 0 && isPunct(tokens[i], ',')) {
      parts.push(tokens.slice(start, i))
      start = i + 1
    }
  }
  if (to > start) parts.push(tokens.slice(start, to))
  return parts
}

/** Reads "a", "a.b" or "db.schema.name" at i. Returns null if no name is there. */
export function readName(tokens, i) {
  if (!isName(tokens[i])) return null
  const parts = [tokens[i].value]
  let end = i + 1
  while (isPunct(tokens[end], '.')) {
    // "db..table" leaves the schema empty.
    if (isPunct(tokens[end + 1], '.')) { end++; continue }
    if (!isName(tokens[end + 1])) break
    parts.push(tokens[end + 1].value)
    end += 2
  }
  return { parts, name: parts.at(-1), schema: parts.at(-2) ?? null, start: i, end }
}

/** The original SQL covered by a run of tokens. */
export const sourceText = (sql, tokens) => (tokens.length ? sql.slice(tokens[0].start, tokens.at(-1).end) : '')
