// Finds types and their members: fields, properties, methods and attributes.
import { closing, compact, is, isId, skipGeneric, splitArgs } from './cursor.js'

const MODIFIERS = new Set([
  'public', 'private', 'protected', 'internal', 'static', 'readonly', 'sealed', 'abstract', 'virtual', 'override',
  'async', 'partial', 'new', 'extern', 'unsafe', 'volatile', 'required', 'file', 'const', 'event', 'ref',
])
const TYPE_WORDS = new Set(['class', 'record', 'struct', 'interface', 'enum'])

/** Reads "[A(x), B]" groups starting at i. */
function readAttributes(file, i) {
  const attributes = []
  while (is(file.tokens[i], '[')) {
    const end = closing(file, i)
    for (const [from, to] of splitArgs(file, i + 1, end)) {
      let j = from
      // "[return: X]" and similar targets.
      if (is(file.tokens[j + 1], ':')) j += 2
      let name = ''
      while (j < to && (file.tokens[j].type === 'id' || is(file.tokens[j], '.'))) name += file.tokens[j++].value
      name = name.split('.').pop().replace(/Attribute$/, '')
      const generic = skipGeneric(file, j)
      const typeArg = generic ? compact(file, j + 1, generic - 1) : null
      if (generic) j = generic
      const args = is(file.tokens[j], '(') ? splitArgs(file, j + 1, closing(file, j)) : []
      attributes.push({ name, typeArg, args })
    }
    i = end + 1
  }
  return { attributes, end: i }
}

export function readParameters(file, open) {
  return splitArgs(file, open + 1, closing(file, open)).map(([from, to]) => {
    const { attributes, end } = readAttributes(file, from)
    let start = end
    const modifiers = []
    while (['this', 'ref', 'out', 'in', 'params', 'scoped'].includes(file.tokens[start]?.value)) modifiers.push(file.tokens[start++].value)
    let stop = start
    while (stop < to && !is(file.tokens[stop], '=')) stop++
    const name = file.tokens[stop - 1]?.value ?? ''
    return {
      name,
      type: compact(file, start, stop - 1),
      attributes,
      modifiers,
      default: stop < to ? compact(file, stop + 1, to) : null,
    }
  })
}

/** Index just past the statement that starts at i (handles "=> expr;" and "= value;"). */
function pastSemicolon(file, i, to) {
  while (i < to && !is(file.tokens[i], ';')) {
    if (is(file.tokens[i], '(') || is(file.tokens[i], '[') || is(file.tokens[i], '{')) i = closing(file, i)
    i++
  }
  return i + 1
}

function readType(file, at, to, attributes, modifiers, found) {
  const { tokens } = file
  const kind = tokens[at].value
  let i = at + 1
  if (kind === 'record' && (isId(tokens[i], 'class') || isId(tokens[i], 'struct'))) i++
  const type = {
    kind,
    name: tokens[i]?.value ?? '',
    typeParams: [],
    file,
    line: tokens[at].line,
    attributes,
    modifiers,
    bases: [],
    fields: [],
    properties: [],
    methods: [],
  }
  i++
  const generic = skipGeneric(file, i)
  if (generic) {
    type.typeParams = splitArgs(file, i + 1, generic - 1).map(([a, b]) => compact(file, a, b))
    i = generic
  }
  // Primary constructor: its parameters act as fields.
  if (is(tokens[i], '(')) {
    for (const p of readParameters(file, i)) type.fields.push({ name: p.name, type: p.type, modifiers: [], value: null })
    i = closing(file, i) + 1
  }
  if (is(tokens[i], ':')) {
    let end = i + 1
    while (end < to && !is(tokens[end], '{') && !is(tokens[end], ';') && !isId(tokens[end], 'where')) {
      if (is(tokens[end], '(')) end = closing(file, end)
      end++
    }
    type.bases = splitArgs(file, i + 1, end).map(([a, b]) => compact(file, a, b).replace(/\(.*$/s, ''))
    i = end
  }
  while (i < to && !is(tokens[i], '{') && !is(tokens[i], ';')) i++
  found.push(type)
  if (is(tokens[i], ';')) return i + 1
  const end = closing(file, i)
  if (kind !== 'enum') readMembers(file, i + 1, end, type, found)
  return end + 1
}

/** One field, property or method starting at i. */
function readMember(file, i, to, attributes, modifiers, type) {
  const { tokens } = file
  const start = i
  while (i < to) {
    const token = tokens[i]
    if (is(token, '<')) {
      i = skipGeneric(file, i) ?? i + 1
      continue
    }
    if (is(token, '[')) {
      i = closing(file, i) + 1
      continue
    }
    if (is(token, '(')) {
      let nameAt = i - 1
      if (is(tokens[nameAt], '>')) while (nameAt > start && !is(tokens[nameAt], '<')) nameAt--
      if (is(tokens[nameAt], '<')) nameAt--
      // A "(" with no name in front of it is a tuple type.
      if (nameAt < start || !isId(tokens[nameAt])) {
        i = closing(file, i) + 1
        continue
      }
      return readMethod(file, start, nameAt, i, to, attributes, modifiers, type)
    }
    if (is(token, '{') || is(token, '=>')) {
      type.properties.push({ name: tokens[i - 1].value, type: compact(file, start, i - 1), attributes, modifiers, line: tokens[i - 1].line })
      if (is(token, '=>')) return pastSemicolon(file, i, to)
      const end = closing(file, i) + 1
      return is(tokens[end], '=') ? pastSemicolon(file, end, to) : end
    }
    if (is(token, '=') || is(token, ';')) {
      const end = is(token, ';') ? i + 1 : pastSemicolon(file, i, to)
      const value = is(token, '=') ? [i + 1, end - 1] : null
      type.fields.push({ name: tokens[i - 1]?.value, type: compact(file, start, i - 1), attributes, modifiers, value })
      return end
    }
    i++
  }
  return to
}

function readMethod(file, start, nameAt, open, to, attributes, modifiers, type) {
  const { tokens } = file
  const name = tokens[nameAt].value
  const method = {
    name,
    returnType: compact(file, start, nameAt),
    parameters: readParameters(file, open),
    attributes,
    modifiers,
    line: tokens[nameAt].line,
    isConstructor: name === type.name && nameAt === start,
    body: null,
  }
  type.methods.push(method)
  let i = closing(file, open) + 1
  while (i < to && !is(tokens[i], '{') && !is(tokens[i], '=>') && !is(tokens[i], ';')) {
    if (is(tokens[i], '(')) i = closing(file, i)
    i++
  }
  if (is(tokens[i], '{')) {
    method.body = [i + 1, closing(file, i)]
    return closing(file, i) + 1
  }
  if (is(tokens[i], '=>')) {
    const end = pastSemicolon(file, i, to)
    method.body = [i + 1, end - 1]
    return end
  }
  return i + 1
}

function readMembers(file, from, to, type, found) {
  const { tokens } = file
  let i = from
  while (i < to) {
    const { attributes, end } = readAttributes(file, i)
    i = end
    const modifiers = []
    while (i < to && isId(tokens[i]) && MODIFIERS.has(tokens[i].value)) modifiers.push(tokens[i++].value)
    if (i >= to) break
    const token = tokens[i]
    if (isId(token) && TYPE_WORDS.has(token.value) && isId(tokens[i + 1])) i = readType(file, i, to, attributes, modifiers, found)
    else if (is(token, ';') || is(token, '{') || is(token, '}')) i++
    else i = readMember(file, i, to, attributes, modifiers, type)
  }
}

/** All types declared in a file. Top-level statements are left to their readers. */
export function readTypes(file) {
  const { tokens } = file
  const found = []
  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i]
    if (!isId(token) || !TYPE_WORDS.has(token.value) || !isId(tokens[i + 1])) continue
    // Walk back over modifiers and attributes that belong to this type.
    let start = i
    while (start > 0 && isId(tokens[start - 1]) && MODIFIERS.has(tokens[start - 1].value)) start--
    let attributeStart = start
    while (attributeStart > 0 && is(tokens[attributeStart - 1], ']')) attributeStart = file.match[attributeStart - 1]
    const { attributes } = readAttributes(file, attributeStart)
    const modifiers = tokens.slice(start, i).map((t) => t.value)
    i = readType(file, i, tokens.length, attributes, modifiers, found) - 1
  }
  return found
}
