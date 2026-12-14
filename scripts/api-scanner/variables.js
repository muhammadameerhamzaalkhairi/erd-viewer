// What is known about the names used inside one method: their types and any
// string values they can hold (procedure names are often passed around).
import { closing, compact, is, isId, skipGeneric } from './cursor.js'
import { typeName } from './project.js'

const NOT_A_TYPE = new Set(['return', 'await', 'new', 'throw', 'else', 'in', 'is', 'as', 'case', 'goto', 'yield'])

/** The type written in front of a name, or null if tokens[i] is not a declaration. */
function declaredType(file, i, from) {
  const { tokens } = file
  let j = i - 1
  if (is(tokens[j], '?')) j--
  while (j >= from && (is(tokens[j], '>') || is(tokens[j], ']'))) {
    if (is(tokens[j], ']')) j = file.match[j] - 1
    else {
      let depth = 1
      for (j -= 1; j >= from && depth > 0; j--) depth += is(tokens[j], '>') ? 1 : is(tokens[j], '<') ? -1 : 0
    }
  }
  if (j < from || !isId(tokens[j]) || NOT_A_TYPE.has(tokens[j].value)) return null
  let start = j
  while (start - 2 >= from && is(tokens[start - 1], '.') && isId(tokens[start - 2])) start -= 2
  return compact(file, start, is(tokens[i - 1], '?') ? i - 1 : i)
}

/** For "var x = ..." the right-hand side sometimes names the type. */
function inferred(file, i) {
  const { tokens } = file
  if (!is(tokens[i], '=')) return null
  let j = i + 1
  if (isId(tokens[j], 'await')) j++
  if (isId(tokens[j], 'new') && isId(tokens[j + 1])) return tokens[j + 1].value
  // scope.ServiceProvider.GetRequiredService<Foo>()
  for (let k = j; k < tokens.length && !is(tokens[k], ';'); k++) {
    if (isId(tokens[k], 'GetRequiredService') || isId(tokens[k], 'GetService')) {
      const end = skipGeneric(file, k + 1)
      if (end) return compact(file, k + 2, end - 1)
    }
  }
  return null
}

/**
 * bindings: parameter name -> string values passed by the caller.
 * typeArgs: generic parameter name -> the caller's concrete type.
 */
export function variables(project, owner, method, bindings, typeArgs) {
  const { file, body } = method
  const { tokens } = file
  const types = new Map()
  const strings = new Map(Object.entries(bindings))

  for (const p of method.parameters) types.set(p.name, p.type)

  const [from, to] = body
  for (let i = from; i < to; i++) {
    const token = tokens[i]
    if (token.type !== 'id') continue
    const next = tokens[i + 1]
    if (!(is(next, '=') || is(next, ';') || isId(next, 'in') || is(next, ')'))) continue
    const type = declaredType(file, i, from)
    if (type) types.set(token.value, type === 'var' ? inferred(file, i + 1) ?? 'var' : type)
    if (is(next, '=')) {
      let end = i + 2
      while (end < to && !is(tokens[end], ';')) end = (is(tokens[end], '(') || is(tokens[end], '[') || is(tokens[end], '{') ? closing(file, end) : end) + 1
      const values = project.strings(file, i + 2, end, owner, strings)
      if (values.length) strings.set(token.value, [...new Set([...(type ? [] : strings.get(token.value) ?? []), ...values])])
    }
  }

  const concrete = (type) => {
    const { name } = typeName(type)
    return typeArgs[name] ?? type
  }

  const typeOf = (name) => {
    const declared = types.get(name) ?? project.field(owner, name)?.type
    return declared && declared !== 'var' ? concrete(declared) : null
  }

  return { typeOf, strings, typeArgument: (type) => typeName(concrete(type)).name }
}
