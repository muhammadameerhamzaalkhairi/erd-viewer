// The scanned backend as one object: files, types, constants and registrations.
import { closing, compact, is, isId, readSource, skipGeneric, splitArgs } from './cursor.js'
import { readTypes } from './declarations.js'

const LIFETIMES = ['AddScoped', 'AddTransient', 'AddSingleton', 'AddHostedService', 'AddDbContext', 'AddExceptionHandler']

/** "Task<List<Foo>?>" -> { name: 'Task', args: ['List<Foo>?'] } */
export function typeName(type) {
  const text = (type ?? '').trim().replace(/\?$/, '')
  const open = text.indexOf('<')
  const head = (open === -1 ? text : text.slice(0, open)).replace(/\[\]$/, '').split('.').pop()
  if (open === -1) return { name: head, args: [] }
  const args = []
  let depth = 0
  let part = ''
  for (const c of text.slice(open + 1, text.lastIndexOf('>'))) {
    if (c === '<' || c === '(') depth++
    if (c === '>' || c === ')') depth--
    if (c === ',' && depth === 0) {
      args.push(part.trim())
      part = ''
    } else part += c
  }
  args.push(part.trim())
  return { name: head, args }
}

function readRegistrations(file, registrations) {
  const { tokens } = file
  for (let i = 0; i < tokens.length; i++) {
    const lifetime = tokens[i].value
    if (!LIFETIMES.includes(lifetime) || !is(tokens[i - 1], '.')) continue
    const generic = skipGeneric(file, i + 1)
    let types = []
    if (generic) types = splitArgs(file, i + 2, generic - 1).map(([a, b]) => typeName(compact(file, a, b)).name)
    else if (is(tokens[i + 1], '(')) {
      // AddScoped(typeof(IRepo<>), typeof(Repo<>))
      for (let j = i + 2; j < closing(file, i + 1); j++) if (isId(tokens[j], 'typeof')) types.push(tokens[j + 2].value)
    }
    if (!types.length) continue
    let implementation = types.at(-1)
    const open = generic ?? i + 1
    // AddScoped<IThing>(sp => new Thing(...))
    if (types.length === 1 && is(tokens[open], '(')) {
      for (let j = open + 1; j < closing(file, open); j++) if (isId(tokens[j], 'new') && isId(tokens[j + 1])) implementation = tokens[j + 1].value
    }
    registrations.set(types[0], { service: types[0], implementation, lifetime: lifetime.slice(3) })
  }
}

/** sources: [{ path, text }] with paths relative to the backend folder. */
export function loadProject(sources) {
  const files = sources.map((source) => readSource(source.path, source.text))
  const types = new Map()
  const registrations = new Map()
  const warnings = []
  const warn = (code, message, file, line) => warnings.push({ code, message, file: file ?? null, line: line ?? null })

  for (const file of files) {
    readRegistrations(file, registrations)
    for (const type of readTypes(file)) {
      const known = types.get(type.name)
      const declare = (member) => ({ ...member, file })
      type.fields = type.fields.map(declare)
      type.methods = type.methods.map(declare)
      if (!known) types.set(type.name, type)
      else {
        // Partial classes, and the rare same name in two namespaces, are merged.
        if (!type.modifiers.includes('partial')) warn('duplicate-type', `"${type.name}" is declared more than once; members were merged`, file.path, type.line)
        for (const key of ['fields', 'properties', 'methods', 'bases', 'attributes']) known[key].push(...type[key])
      }
    }
  }

  /** The class and everything it inherits from that was scanned. */
  const lineage = (name, seen = new Set()) => {
    const type = types.get(name)
    if (!type || seen.has(name)) return []
    seen.add(name)
    return [type, ...type.bases.flatMap((base) => lineage(typeName(base).name, seen))]
  }

  /** Concrete class behind a declared type: DI registration, the class itself, or its only implementer. */
  const resolve = (declared) => {
    const { name } = typeName(declared)
    const registered = registrations.get(name)
    if (registered && types.has(registered.implementation)) return types.get(registered.implementation)
    const type = types.get(name)
    if (type && type.kind !== 'interface') return type
    if (!type) return null
    const implementers = [...types.values()].filter((t) => t.kind !== 'interface' && t.bases.some((b) => typeName(b).name === name))
    return implementers.length === 1 ? implementers[0] : null
  }

  const field = (type, name) => {
    for (const t of lineage(type.name)) {
      const found = t.fields.find((f) => f.name === name) ?? t.properties.find((p) => p.name === name)
      if (found) return found
    }
    return null
  }

  /**
   * Every string an expression can be: literals joined with "+", constants of
   * scanned classes, static arrays and "a ? b : c". Unknown parts give [].
   */
  const strings = (file, from, to, owner, locals, depth = 0) => {
    const { tokens } = file
    if (depth > 6 || to <= from) return []
    let question = -1
    for (let i = from; i < to; i++) {
      if (is(tokens[i], '(') || is(tokens[i], '[') || is(tokens[i], '{')) i = closing(file, i)
      else if (is(tokens[i], '?')) question = question === -1 ? i : question
      else if (is(tokens[i], ':') && question !== -1) {
        return [...strings(file, question + 1, i, owner, locals, depth + 1), ...strings(file, i + 1, to, owner, locals, depth + 1)]
      }
    }
    let result = ''
    for (let i = from; i < to; i++) {
      const token = tokens[i]
      if (token.type === 'str' && !token.holes.length) result += token.value
      else if (token.type === 'id') {
        let scope = owner
        let name = token.value
        if (is(tokens[i + 1], '.') && types.has(name)) {
          scope = types.get(name)
          name = tokens[i + 2]?.value
          i += 2
        } else if (locals?.has(name) && i === from && to === from + 1) return locals.get(name)
        const constant = scope && field(scope, name)
        if (!constant?.value) return []
        const [a, b] = constant.value
        const values = strings(constant.file, a, b, scope, null, depth + 1)
        if (values.length !== 1) return i === from && i === to - 1 ? values : []
        result += values[0]
      } else return []
      if (i + 1 < to && !is(tokens[i + 1], '+')) return []
      i++
    }
    return [result]
  }

  /** Values of a constant array such as new[] { "A", RoleCodes.B }. */
  const list = (owner, name) => {
    const found = owner && field(owner, name)
    if (!found?.value) return null
    const { file } = found
    let open = found.value[0]
    while (open < found.value[1] && !is(file.tokens[open], '{') && !is(file.tokens[open], '[')) open++
    if (open >= found.value[1]) return null
    const values = splitArgs(file, open + 1, closing(file, open)).map(([a, b]) => strings(file, a, b, owner, null)[0])
    return values.every((value) => value !== undefined) ? values : null
  }

  return { files, types, registrations, warnings, warn, lineage, resolve, field, strings, list }
}
