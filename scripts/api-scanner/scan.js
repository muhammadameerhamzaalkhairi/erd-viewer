// Turns C# sources plus schema.json into the contents of api.json.
import { chainBuilder } from './chain.js'
import { buildDbModel } from './dbModel.js'
import { loadProject, typeName } from './project.js'
import { controllerEndpoints, hasFallbackPolicy, minimalEndpoints } from './routes.js'
import { schemaNames } from './schemaNames.js'

const BACKGROUND_BASES = /^(BackgroundService|IHostedService|AuthenticationHandler|IExceptionHandler|IMiddleware|Hub)$/
const BACKGROUND_METHODS = new Set(['ExecuteAsync', 'StartAsync', 'DoWork', 'HandleAuthenticateAsync', 'HandleAsync', 'TryHandleAsync', 'InvokeAsync'])

/** Code that reaches the database without an endpoint: jobs, auth, error handling. */
function backgroundEntries(project) {
  const hosted = new Set([...project.registrations.values()].filter((r) => r.lifetime === 'HostedService').map((r) => r.implementation))
  const entries = []
  for (const type of project.types.values()) {
    const bases = type.bases.map((b) => typeName(b).name)
    if (!hosted.has(type.name) && !bases.some((b) => BACKGROUND_BASES.test(b))) continue
    for (const method of type.methods) {
      const hubMethod = bases.includes('Hub') && method.modifiers.includes('public')
      if (method.body && !method.isConstructor && (hubMethod || BACKGROUND_METHODS.has(method.name))) entries.push({ type, method })
    }
  }
  return entries
}

function checkDependencies(project, controllers) {
  const seen = new Set()
  const visit = (type) => {
    if (!type || seen.has(type.name)) return
    seen.add(type.name)
    for (const constructor of type.methods.filter((m) => m.isConstructor)) {
      for (const parameter of constructor.parameters) {
        const { name } = typeName(parameter.type)
        if (!project.types.has(name)) continue
        const resolved = project.resolve(parameter.type)
        if (!resolved) project.warn('unresolved-dependency', `${type.name} needs "${name}", but no implementation was found`, type.file.path, constructor.line)
        else if (!project.registrations.has(name)) project.warn('unregistered-dependency', `${type.name} needs "${name}", which is not registered`, type.file.path, constructor.line)
        visit(resolved)
      }
    }
  }
  controllers.forEach((c) => visit(project.types.get(c.name)))
}

/** Tables an entry point touches, directly and through stored procedures. */
function touched(chain, methods) {
  const sets = { read: new Set(), write: new Set(), viaRead: new Set(), viaWrite: new Set(), procedures: new Set() }
  let queries = 0
  const walk = (step) => {
    for (const query of methods[step.method].queries) {
      queries++
      const procedure = query.kind === 'storedProcedure'
      if (procedure) sets.procedures.add(query.procedure)
      query.reads.forEach((t) => sets[procedure ? 'viaRead' : 'read'].add(t))
      query.writes.forEach((t) => sets[procedure ? 'viaWrite' : 'write'].add(t))
    }
    step.children.forEach(walk)
  }
  walk(chain)
  const sorted = (set) => [...set].sort()
  return {
    tables: { read: sorted(sets.read), write: sorted(sets.write) },
    viaProcedures: { read: sorted(sets.viaRead), write: sorted(sets.viaWrite) },
    procedures: sorted(sets.procedures),
    queryCount: queries,
  }
}

function usageOf(entries) {
  const tables = {}
  const procedures = {}
  const note = (list, id) => !list.includes(id) && list.push(id)
  for (const entry of entries) {
    const table = (id) => (tables[id] ??= { readBy: [], writtenBy: [] })
    for (const id of [...entry.tables.read, ...entry.viaProcedures.read]) note(table(id).readBy, entry.id)
    for (const id of [...entry.tables.write, ...entry.viaProcedures.write]) note(table(id).writtenBy, entry.id)
    for (const id of entry.procedures) note((procedures[id] ??= []), entry.id)
  }
  return { tables, procedures }
}

/** sources: [{ path, text }]; schema: the parsed schema.json. */
export function scan(sources, schema) {
  const project = loadProject(sources)
  const names = schemaNames(schema)
  const model = buildDbModel(project, names)
  const { build, methods } = chainBuilder(project, model, names)

  const controllers = controllerEndpoints(project)
  const fallback = hasFallbackPolicy(project)
  const ids = new Set()

  const describe = ({ owner, method, ...endpoint }, id) => {
    let unique = id
    for (let n = 2; ids.has(unique); n++) unique = `${id} #${n}`
    if (unique !== id) project.warn('duplicate-route', `More than one action answers ${id}`, endpoint.file, endpoint.line)
    ids.add(unique)
    const chain = build({ type: owner, method })
    return { id: unique, ...endpoint, chain, ...touched(chain, methods) }
  }

  const endpoints = [...controllers.flatMap((c) => c.endpoints), ...minimalEndpoints(project)].map((endpoint) => {
    const { auth } = endpoint
    auth.signInByDefault = fallback && !auth.required && !auth.anonymous
    return describe(endpoint, `${endpoint.verb} ${endpoint.route}`)
  })
  for (const controller of controllers) controller.endpoints = endpoints.filter((e) => e.controller === controller.name).map((e) => e.id)

  const background = backgroundEntries(project)
    .map(({ type, method }) => describe({ owner: type, method, action: `${type.name}.${method.name}`, file: method.file.path, line: method.line }, `${type.name}.${method.name}`))
    .filter((entry) => entry.queryCount > 0)

  checkDependencies(project, controllers)

  // Only methods some chain uses are kept.
  const used = new Set()
  const collect = (step) => {
    used.add(step.method)
    step.children.forEach(collect)
  }
  ;[...endpoints, ...background].forEach((e) => collect(e.chain))

  const warnings = [...new Map(project.warnings.map((w) => [`${w.code}|${w.message}|${w.file}|${w.line}`, w])).values()]

  return {
    formatVersion: 1,
    controllers,
    endpoints,
    background,
    methods: Object.fromEntries(Object.entries(methods).filter(([id]) => used.has(id))),
    services: [...project.registrations.values()].filter((r) => project.types.has(r.implementation)),
    usage: usageOf(endpoints),
    warnings,
  }
}
