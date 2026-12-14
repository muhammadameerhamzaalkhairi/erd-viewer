// Endpoints: controller actions and minimal API mappings, with routes and auth.
import { closing, compact, is, isId, splitArgs } from './cursor.js'
import { typeName } from './project.js'

const VERB = /^Http(Get|Post|Put|Patch|Delete|Head|Options)$/
const SIMPLE = new Set(['string', 'int', 'long', 'bool', 'Guid', 'DateTime', 'DateTimeOffset', 'DateOnly', 'TimeOnly', 'decimal', 'double', 'float', 'byte', 'short', 'char', 'Int32', 'Int64', 'Boolean', 'String'])

const argumentStrings = (project, file, args, owner) => args.flatMap(([a, b]) => project.strings(file, a, b, owner, null))

/** The first plain (not "Name = x") argument as a string, or null. */
function template(project, attribute, file, owner) {
  const arg = attribute.args.find(([a]) => !is(file.tokens[a + 1], '='))
  return arg ? project.strings(file, arg[0], arg[1], owner, null)[0] ?? null : null
}

function named(file, attribute, name) {
  const arg = attribute.args.find(([a]) => file.tokens[a].value === name && is(file.tokens[a + 1], '='))
  return arg ? [arg[0] + 2, arg[1]] : null
}

export function join(...parts) {
  let route = ''
  for (const part of parts) {
    if (!part) continue
    if (part.startsWith('/') || part.startsWith('~/')) route = part.replace(/^~?\//, '')
    else route = route ? `${route.replace(/\/$/, '')}/${part}` : part
  }
  return `/${route.replace(/\/$/, '')}`
}

export function readAuth(project, sources) {
  const roles = new Set()
  const policies = new Set()
  let authorize = false
  let anonymous = false
  for (const { attributes, file, owner } of sources) {
    for (const attribute of attributes) {
      if (attribute.name === 'AllowAnonymous') anonymous = true
      if (attribute.name !== 'Authorize') continue
      authorize = true
      const value = named(file, attribute, 'Roles')
      // A role list that cannot be evaluated is shown as written.
      if (value) {
        const found = project.strings(file, value[0], value[1], owner, null)
        const text = found[0] ?? compact(file, value[0], value[1])
        text.split(',').forEach((role) => role.trim() && roles.add(role.trim()))
      }
      const policy = named(file, attribute, 'Policy')
      if (policy) argumentStrings(project, file, [policy], owner).forEach((p) => policies.add(p))
      const positional = template(project, attribute, file, owner)
      if (positional) policies.add(positional)
    }
  }
  return { required: authorize && !anonymous, anonymous, roles: [...roles], policies: [...policies] }
}

function parameterSource(parameter, routeText, project) {
  const attribute = parameter.attributes.map((a) => a.name).find((n) => /^From\w+$/.test(n))
  if (attribute) return attribute.slice(4).toLowerCase()
  if (new RegExp(`\\{\\*?${parameter.name}(\\W|$)`, 'i').test(routeText)) return 'route'
  const { name } = typeName(parameter.type)
  if (/^IFormFile/.test(name)) return 'form'
  if (SIMPLE.has(name) || project.types.get(name)?.kind === 'enum') return 'query'
  return 'body'
}

export function readParameterList(project, parameters, routeText) {
  return parameters
    .filter((p) => typeName(p.type).name !== 'CancellationToken')
    .map((p) => ({ name: p.name, type: p.type, source: parameterSource(p, routeText, project) }))
    .filter((p) => p.source !== 'services')
}

const isController = (project, type) =>
  type.kind === 'class' &&
  !type.modifiers.includes('abstract') &&
  project.lineage(type.name).some((t) => t.attributes.some((a) => a.name === 'ApiController') || t.bases.some((b) => /^(Controller|ControllerBase)$/.test(typeName(b).name)))

/** Controller classes and one endpoint per verb and route of each action. */
export function controllerEndpoints(project) {
  const controllers = []
  for (const type of project.types.values()) {
    if (!isController(project, type)) continue
    const lineage = project.lineage(type.name)
    const inherited = (name) => lineage.find((t) => t.attributes.some((a) => a.name === name))
    const short = type.name.replace(/Controller$/, '')
    const routed = inherited('Route')
    const routes = routed ? routed.attributes.filter((a) => a.name === 'Route').map((a) => template(project, a, routed.file, type) ?? '') : ['']
    const areaOwner = inherited('Area')
    const area = areaOwner ? template(project, areaOwner.attributes.find((a) => a.name === 'Area'), areaOwner.file, type) ?? '' : ''
    const classAuth = lineage.map((t) => ({ attributes: t.attributes, file: t.file, owner: type }))

    const controller = { name: type.name, file: type.file.path, line: type.line, route: routes[0] ? join(routes[0].replace('[controller]', short).replace('[area]', area)) : '', endpoints: [] }

    for (const method of lineage.flatMap((t) => t.methods)) {
      if (!method.body || method.isConstructor || !method.modifiers.includes('public') || method.modifiers.includes('static')) continue
      if (method.attributes.some((a) => a.name === 'NonAction')) continue
      const mappings = []
      for (const attribute of method.attributes) {
        const verb = VERB.exec(attribute.name)
        if (verb) mappings.push({ verb: verb[1].toUpperCase(), template: template(project, attribute, method.file, type) })
        if (attribute.name === 'AcceptVerbs') argumentStrings(project, method.file, attribute.args, type).forEach((v) => mappings.push({ verb: v.toUpperCase(), template: null }))
      }
      if (!mappings.length) continue
      const methodRoutes = method.attributes.filter((a) => a.name === 'Route').map((a) => template(project, a, method.file, type))
      const produced = method.attributes.find((a) => a.name === 'ProducesResponseType' && a.typeArg && a.args.some(([a1, b1]) => /20\d/.test(compact(method.file, a1, b1))))

      for (const mapping of mappings) {
        for (const prefix of routes) {
          for (const own of mapping.template !== null ? [mapping.template] : methodRoutes.length ? methodRoutes : [null]) {
            const route = join(prefix, own)
              .replace(/\[controller\]/gi, short)
              .replace(/\[area\]/gi, area)
              .replace(/\[action\]/gi, method.name.replace(/Async$/, ''))
            controller.endpoints.push({
              controller: type.name,
              verb: mapping.verb,
              route,
              action: method.name,
              parameters: readParameterList(project, method.parameters, route),
              returnType: method.returnType,
              produces: produced?.typeArg ?? null,
              auth: readAuth(project, [...classAuth, { attributes: method.attributes, file: method.file, owner: type }]),
              file: method.file.path,
              line: method.line,
              owner: type,
              method,
            })
          }
        }
      }
    }
    controllers.push(controller)
  }
  return controllers.sort((a, b) => a.name.localeCompare(b.name))
}

/** app.MapGet("/x", handler) and groups made with MapGroup. */
export function minimalEndpoints(project) {
  const endpoints = []
  for (const file of project.files) {
    const { tokens } = file
    const groups = new Map()
    for (let i = 0; i < tokens.length; i++) {
      if (!is(tokens[i - 1], '.') || !is(tokens[i + 1], '(')) continue
      const receiver = tokens[i - 2]?.value
      const args = () => splitArgs(file, i + 2, closing(file, i + 1))
      if (tokens[i].value === 'MapGroup') {
        const prefix = args()[0]
        const variable = is(tokens[i - 3], '=') ? tokens[i - 4].value : null
        if (variable && prefix) groups.set(variable, join(groups.get(receiver), project.strings(file, prefix[0], prefix[1], null, null)[0]))
        continue
      }
      const verb = /^Map(Get|Post|Put|Patch|Delete)$/.exec(tokens[i].value)
      if (!verb) continue
      const [pattern, handler] = args()
      if (!pattern || !handler) continue
      const route = join(groups.get(receiver), project.strings(file, pattern[0], pattern[1], null, null)[0] ?? compact(file, pattern[0], pattern[1]))

      // Calls chained after the mapping set its authorisation.
      const chain = []
      for (let j = closing(file, i + 1) + 1; is(tokens[j], '.') && is(tokens[j + 2], '('); j = closing(file, j + 2) + 1) chain.push(tokens[j + 1].value)

      let method = null
      let owner = null
      let parameters = []
      let [start, end] = handler
      if (isId(tokens[start], 'async')) start++
      let arrow = start
      while (arrow < end && !is(tokens[arrow], '=>')) arrow++
      if (arrow < end) {
        const open = start
        if (is(tokens[open], '(')) {
          parameters = splitArgs(file, open + 1, closing(file, open)).map(([a, b]) => ({ name: tokens[b - 1].value, type: compact(file, a, b - 1), attributes: [], modifiers: [], default: null }))
        }
        const block = is(tokens[arrow + 1], '{')
        method = { name: `${verb[1]} ${route}`, parameters, modifiers: ['static'], attributes: [], line: tokens[i].line, file, body: block ? [arrow + 2, closing(file, arrow + 1)] : [arrow + 1, end] }
        owner = { name: 'Endpoints', fields: [], properties: [], methods: [], bases: [], typeParams: [], attributes: [], file }
      } else {
        const name = tokens[end - 1].value
        owner = project.types.get(end - start > 1 ? tokens[end - 3].value : '') ?? [...project.types.values()].find((t) => t.methods.some((m) => m.name === name))
        method = owner?.methods.find((m) => m.name === name) ?? null
        parameters = method?.parameters ?? []
      }
      if (!method) {
        project.warn('unresolved-handler', `The handler of ${verb[1].toUpperCase()} ${route} was not found`, file.path, tokens[i].line)
        continue
      }
      endpoints.push({
        controller: null,
        verb: verb[1].toUpperCase(),
        route,
        action: method.name,
        parameters: readParameterList(project, parameters.filter((p) => !project.resolve(p.type)?.methods.some((m) => !m.isConstructor)), route),
        returnType: method.returnType ?? '',
        produces: null,
        auth: { required: chain.includes('RequireAuthorization') && !chain.includes('AllowAnonymous'), anonymous: chain.includes('AllowAnonymous'), roles: [], policies: [] },
        file: file.path,
        line: tokens[i].line,
        owner,
        method,
      })
    }
  }
  return endpoints
}

/** Is every endpoint protected unless it says otherwise? */
export const hasFallbackPolicy = (project) =>
  project.files.some((file) => file.tokens.some((t) => t.value === 'FallbackPolicy') && file.tokens.some((t) => t.value === 'RequireAuthenticatedUser'))
