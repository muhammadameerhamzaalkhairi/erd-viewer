// The validation report printed after a scan.

/** A second, simpler count of [Http*] attributes, to check the endpoint count. */
export function countHttpAttributes(sources) {
  return sources.reduce((total, { text }) => {
    const code = text.replace(/\/\*[\s\S]*?\*\/|\/\/.*$|"(?:\\.|[^"\\\n])*"/gm, (m) => (m.startsWith('"') ? '""' : ''))
    return total + (code.match(/[[,]\s*Http(Get|Post|Put|Patch|Delete|Head|Options)\b/g)?.length ?? 0)
  }, 0)
}

export function printReport(api, sources, log = console.log) {
  const { endpoints, controllers, methods, warnings, background } = api
  const verbs = {}
  for (const { verb } of endpoints) verbs[verb] = (verbs[verb] ?? 0) + 1
  const kinds = {}
  for (const method of Object.values(methods)) for (const query of method.queries) kinds[query.kind] = (kinds[query.kind] ?? 0) + 1
  const idle = endpoints.filter((e) => !e.queryCount)

  log(`C# files:       ${sources.length}`)
  log(`Controllers:    ${controllers.length}`)
  log(`Endpoints:      ${endpoints.length} (${Object.entries(verbs).map(([v, n]) => `${v} ${n}`).join(', ')})`)
  const fromControllers = endpoints.filter((e) => e.controller).length
  const attributes = countHttpAttributes(sources)
  log(`Cross-check:    ${attributes} [Http*] attributes, ${fromControllers} controller endpoints${attributes === fromControllers ? ' (match)' : ' (MISMATCH)'}`)
  log(`Background:     ${background.length} entry points that use the database`)
  log(`Queries:        ${Object.entries(kinds).map(([k, n]) => `${k} ${n}`).join(', ') || 'none'} (counted once per method)`)
  log(`Stored procs:   ${Object.keys(api.usage.procedures).length} called by endpoints`)
  log(`Tables:         ${Object.keys(api.usage.tables).length} touched by endpoints`)

  log(`\nEndpoints with no database access found: ${idle.length}`)
  for (const endpoint of idle) log(`  ${endpoint.id}  (${endpoint.file}:${endpoint.line})`)

  const unresolved = warnings.filter((w) => /unresolved|unregistered|unknown/.test(w.code)).length
  log(`\nUnresolved tables, procedures or dependencies: ${unresolved}`)
  log(`Warnings: ${warnings.length}`)
  for (const w of warnings) log(`  [${w.code}] ${w.message}${w.file ? `  (${w.file}:${w.line})` : ''}`)
}
