// Calls from one method into other scanned methods.
import { closing, compact, is, isId, skipGeneric, splitArgs } from './cursor.js'
import { typeName } from './project.js'

const KEYWORDS = new Set(['if', 'for', 'foreach', 'while', 'switch', 'catch', 'using', 'lock', 'nameof', 'typeof', 'return', 'new', 'await', 'base', 'this', 'default', 'sizeof', 'when'])

const accepts = (method, count) => {
  const required = method.parameters.filter((p) => p.default === null && !p.modifiers.includes('params')).length
  const open = method.parameters.some((p) => p.modifiers.includes('params'))
  return count >= required && (open || count <= method.parameters.length)
}

/** The overload that fits the argument count, searching base classes too. */
function findMethod(project, type, name, count, isStatic) {
  const methods = project.lineage(type.name).flatMap((t) => t.methods.filter((m) => m.name === name && !m.isConstructor && m.body))
  const usable = isStatic ? methods.filter((m) => m.modifiers.includes('static')) : methods
  return usable.find((m) => accepts(m, count)) ?? usable[0] ?? null
}

/** Returns [{ type, method, bindings, typeArgs, line, at, argumentTokens }]. */
export function findCalls({ project, model, owner, method, vars }) {
  const { file, body } = method
  const { tokens } = file
  const calls = []
  const [from, to] = body

  for (let i = from; i < to; i++) {
    const token = tokens[i]
    if (token.type !== 'id' || KEYWORDS.has(token.value)) continue
    const generic = skipGeneric(file, i + 1)
    const open = generic ?? i + 1
    if (!is(tokens[open], '(')) continue

    const args = splitArgs(file, open + 1, closing(file, open))
    let target = null
    let declared = null
    let isStatic = false

    if (is(tokens[i - 1], '.') || is(tokens[i - 1], '?.')) {
      const receiver = tokens[i - 2]
      const chained = is(tokens[i - 3], '.') && !isId(tokens[i - 4], 'this')
      if (!isId(receiver) || chained) continue
      if (receiver.value === 'this' || receiver.value === 'base') target = owner
      else {
        declared = vars.typeOf(receiver.value)
        if (declared) {
          if (model.isContext(typeName(declared).name) || model.entities.has(typeName(declared).name)) continue
          target = project.resolve(declared)
        } else if (project.types.has(receiver.value)) {
          target = project.types.get(receiver.value)
          isStatic = true
        }
      }
    } else if (!isId(tokens[i - 1], 'new')) target = owner

    if (!target) continue
    const found = findMethod(project, target, token.value, args.length, isStatic)
    // A declaration such as a local function is not a call to itself.
    if (!found || (found.file === file && found.line === token.line && !is(tokens[i - 1], '.'))) continue

    const bindings = {}
    args.forEach(([a, b], n) => {
      let parameter = found.parameters[n]
      if (isId(tokens[a]) && is(tokens[a + 1], ':')) {
        parameter = found.parameters.find((p) => p.name === tokens[a].value)
        a += 2
      }
      if (!parameter || parameter.modifiers.includes('params')) return
      const values = project.strings(file, a, b, owner, vars.strings)
      if (values.length) bindings[parameter.name] = values
    })

    // Generic repositories: IRepo<Paper> fixes T to Paper inside Repo<T>.
    const typeArgs = {}
    const given = declared ? typeName(declared).args : []
    target.typeParams?.forEach((name, n) => given[n] && (typeArgs[name] = vars.typeArgument(given[n])))
    if (generic) {
      const explicit = splitArgs(file, i + 2, generic - 1).map(([a, b]) => compact(file, a, b))
      if (found.parameters) explicit.forEach((type, n) => (typeArgs[['T', 'TEntity'][n] ?? `T${n}`] ??= vars.typeArgument(type)))
    }

    const declaredIn = project.lineage(target.name).find((t) => t.methods.includes(found)) ?? target
    calls.push({ type: target, declaredIn, method: found, bindings, typeArgs, line: token.line, at: i, argumentTokens: args })
  }
  return calls
}
