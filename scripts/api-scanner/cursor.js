// Helpers for walking a token list.
import { tokenize } from './tokenizer.js'

const OPENERS = { '(': ')', '[': ']', '{': '}' }

export const is = (token, value) => !!token && token.type === 'punct' && token.value === value
export const isId = (token, value) => !!token && token.type === 'id' && (value === undefined || token.value === value)

/** A source file with its tokens and the position of every bracket's partner. */
export function readSource(path, text) {
  const tokens = tokenize(text)
  const match = new Int32Array(tokens.length).fill(-1)
  const open = []
  tokens.forEach((token, i) => {
    if (token.type !== 'punct') return
    if (OPENERS[token.value]) open.push(i)
    else if (token.value === ')' || token.value === ']' || token.value === '}') {
      const from = open.pop()
      if (from !== undefined) {
        match[from] = i
        match[i] = from
      }
    }
  })
  return { path, text, tokens, match }
}

/** Partner of the bracket at i; a broken file runs to the end rather than looping. */
export const closing = (file, i) => (file.match[i] === -1 ? file.tokens.length - 1 : file.match[i])

/** If tokens[i] opens a generic argument list, the index after its ">"; otherwise null. */
export function skipGeneric(file, i) {
  const { tokens } = file
  if (!is(tokens[i], '<')) return null
  let depth = 0
  for (let j = i; j < tokens.length; j++) {
    const token = tokens[j]
    if (is(token, '<')) depth++
    else if (is(token, '>')) {
      if (--depth === 0) return j + 1
    } else if (is(token, '(') || is(token, '[')) j = closing(file, j)
    else if (!(token.type === 'id' || [',', '.', '?', '::', '*'].includes(token.value))) return null
  }
  return null
}

/** Splits [from, to) at top-level commas into [start, end) ranges. */
export function splitArgs(file, from, to) {
  const parts = []
  let start = from
  for (let i = from; i < to; i++) {
    const token = file.tokens[i]
    if (is(token, '(') || is(token, '[') || is(token, '{')) i = closing(file, i)
    else if (is(token, '<')) i = (skipGeneric(file, i) ?? i + 1) - 1
    else if (is(token, ',')) {
      parts.push([start, i])
      start = i + 1
    }
  }
  if (to > start) parts.push([start, to])
  return parts
}

export const textOf = (file, from, to) => (to > from ? file.text.slice(file.tokens[from].start, file.tokens[to - 1].end) : '')

/** The text of a range written as one tidy line, for type names and defaults. */
export const compact = (file, from, to) => textOf(file, from, to).replace(/\s+/g, ' ')

/** Source lines of a range with the shared indentation removed. */
export function snippet(file, from, to, maxLines = 40) {
  if (to <= from) return ''
  const start = file.tokens[from].start
  const lineStart = file.text.lastIndexOf('\n', start) + 1
  const lines = file.text.slice(lineStart, file.tokens[to - 1].end).split(/\r?\n/)
  const indent = Math.min(...lines.filter((l) => l.trim()).map((l) => l.match(/^\s*/)[0].length))
  const kept = lines.slice(0, maxLines).map((l) => l.slice(indent))
  if (lines.length > maxLines) kept.push(`// ... ${lines.length - maxLines} more lines`)
  return kept.join('\n')
}
