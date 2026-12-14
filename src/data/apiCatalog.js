// Endpoints as items that can be picked like tables and procedures, grouped by controller.
import { endpointRoles, indexUsage } from './apiUsage.js'

/** "/api/papers/{id:int:min(1)}" -> "/papers/{id}": what tells routes apart in a narrow list. */
export const shortRoute = (route) => route.replace(/\{(\*?\w+)[^{}]*(\{[^{}]*\}[^{}]*)*\}/g, '{$1}').replace(/^\/api(?=\/)/i, '')

const byRoute = (a, b) => a.route.localeCompare(b.route) || a.verb.localeCompare(b.verb)

function toItem(endpoint, background) {
  const label = background ? endpoint.id : `${endpoint.verb} ${shortRoute(endpoint.route)}`
  const roles = endpointRoles(endpoint)
  return {
    key: `endpoint:${endpoint.id}`,
    kind: 'endpoint',
    id: endpoint.id,
    label,
    verb: background ? null : endpoint.verb,
    route: background ? null : shortRoute(endpoint.route),
    // Everything the filter can match: verb, both forms of the route, and the method.
    text: `${label} ${endpoint.route ?? ''} ${endpoint.controller ?? ''} ${endpoint.action}`.toLowerCase(),
    roles,
    dim: Object.keys(roles).length > 0,
    focus: Object.keys(roles),
    object: { ...endpoint, background },
  }
}

export function buildApiCatalog(api, findRoutine = () => null) {
  const groups = []
  const controllers = new Set(api.controllers.map((c) => c.name))
  const endpoints = new Map(api.endpoints.map((e) => [e.id, e]))
  for (const controller of api.controllers) {
    const items = controller.endpoints.map((id) => endpoints.get(id)).sort(byRoute).map((e) => toItem(e, false))
    groups.push({ key: controller.name, title: controller.name.replace(/Controller$/, ''), items })
  }
  const minimal = api.endpoints.filter((e) => !controllers.has(e.controller)).sort(byRoute)
  if (minimal.length) groups.push({ key: 'minimal', title: 'Minimal APIs', items: minimal.map((e) => toItem(e, false)) })
  const count = api.endpoints.length
  // Jobs and request middleware also reach the database, but are not endpoints.
  if (api.background.length) groups.push({ key: 'background', title: 'Background', items: api.background.map((e) => toItem(e, true)) })

  const items = groups.flatMap((g) => g.items)
  return { groups, count, items, methods: api.methods, ...indexUsage(items, findRoutine) }
}

/** Every word must appear, so "post paper" finds POST routes about papers. */
export function filterGroups(groups, query) {
  const words = query.trim().toLowerCase().split(/\s+/).filter(Boolean)
  if (!words.length) return groups
  const has = (text) => words.every((word) => text.includes(word))
  return groups
    .map((group) => (has(group.key.toLowerCase()) ? group : { ...group, items: group.items.filter((item) => has(item.text)) }))
    .filter((group) => group.items.length)
}
