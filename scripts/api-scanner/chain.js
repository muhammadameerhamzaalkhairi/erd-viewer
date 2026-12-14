// Follows calls from an entry method into services, recording every hop that
// leads to the database.
import { closing } from './cursor.js'
import { findCalls } from './calls.js'
import { findQueries } from './queries.js'
import { variables } from './variables.js'

const MAX_DEPTH = 8

function layerOf(type, method, model) {
  if (/Controller$/.test(type.name)) return 'controller'
  if (/Repository$/.test(type.name)) return 'repository'
  if (model.isContext(type.name)) return 'data'
  return method.modifiers.includes('static') ? 'helper' : 'service'
}

export function chainBuilder(project, model, names) {
  const methods = {}
  const analysed = new Map()

  /** One method as called with these string and type arguments. */
  const analyse = ({ type, declaredIn = type, method, bindings = {}, typeArgs = {} }) => {
    const values = [...Object.values(bindings).flat(), ...Object.values(typeArgs)]
    let id = `${type.name}.${method.name}`
    if (values.length) id += `(${values.join(', ')})`
    // Overloads share a name; the line keeps them apart.
    if (methods[id] && (methods[id].line !== method.line || methods[id].file !== method.file.path)) id += `:${method.line}`
    if (!analysed.has(id)) {
      const vars = variables(project, type, method, bindings, typeArgs)
      const calls = findCalls({ project, model, owner: type, method, vars })
      // Strings handed to a followed method are reported there, not here.
      const skip = new Set()
      for (const call of calls) {
        if (!Object.keys(call.bindings).length) continue
        for (let i = call.at; i < closing(method.file, call.at + 1); i++) if (method.file.tokens[i].type === 'str') skip.add(i)
      }
      const queries = findQueries({ project, model, names, owner: type, method, vars, skip })
      methods[id] = { class: declaredIn.name, method: method.name, layer: layerOf(declaredIn, method, model), file: method.file.path, line: method.line, queries }
      analysed.set(id, calls)
    }
    return { id, calls: analysed.get(id) }
  }

  /**
   * The call tree of one entry point. A method appears once; branches without any
   * database work are dropped, except the first hop out of the entry method.
   */
  const build = (entry) => {
    const seen = new Set()
    const walk = (target, depth, line) => {
      const { id, calls } = analyse(target)
      if (seen.has(id)) return null
      seen.add(id)
      const children = []
      if (depth < MAX_DEPTH) {
        for (const call of calls) {
          const child = walk(call, depth + 1, call.line)
          if (child) children.push(child)
        }
      } else if (calls.length) project.warn('depth-limit', `Calls deeper than ${MAX_DEPTH} were not followed from ${id}`, methods[id].file, methods[id].line)
      // The first hop into a service is kept even without database work; helpers are not.
      const idle = !children.length && !methods[id].queries.length
      if (idle && (depth > 1 || (depth === 1 && methods[id].layer === 'helper'))) return null
      return { method: id, line, children }
    }
    return walk(entry, 0, null)
  }

  return { build, methods }
}
