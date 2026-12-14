// Groups tables into modules using only their foreign keys, so it works for any
// database. Hubs (tables nearly everything points at) would glue all modules
// together, so they are set aside into their own "core" group first.

const HUB_NEIGHBOURS = 8 // connected to this many tables makes a hub...
const HUB_SHARE = 0.1 // ...but never more than this share of all tables
const TINY = 2 // groups this small are merged into the nearest one
const MAX_SHARE = 0.2 // keeps one module from swallowing the diagram

export const CORE = 'core'
export const UNRELATED = 'unrelated'

/** Map of table -> Map(neighbour -> number of foreign keys between them). */
export function adjacency(ids, links) {
  const graph = new Map(ids.map((id) => [id, new Map()]))
  for (const { parent, child } of links) {
    if (parent === child) continue
    graph.get(parent).set(child, (graph.get(parent).get(child) ?? 0) + 1)
    graph.get(child).set(parent, (graph.get(child).get(parent) ?? 0) + 1)
  }
  return graph
}

export function findHubs(graph) {
  return [...graph]
    .filter(([, near]) => near.size >= HUB_NEIGHBOURS)
    .sort((a, b) => b[1].size - a[1].size || a[0].localeCompare(b[0]))
    .slice(0, Math.max(1, Math.ceil(graph.size * HUB_SHARE)))
    .map(([id]) => id)
}

/**
 * Greedy modularity merging: keep joining the two groups that are most linked
 * compared with what chance would predict. Deterministic, unlike label spreading.
 */
function communities(ids, graph, maxSize) {
  const inside = (id) => [...graph.get(id)].filter(([other]) => ids.has(other))
  const groups = new Map([...ids].sort().map((id) => [id, { members: [id], degree: inside(id).reduce((sum, [, n]) => sum + n, 0), near: new Map(inside(id)) }]))
  const total = [...groups.values()].reduce((sum, group) => sum + group.degree, 0) || 1

  for (;;) {
    let best = null
    for (const [a, group] of groups) {
      for (const [b, weight] of group.near) {
        if (a >= b || group.members.length + groups.get(b).members.length > maxSize) continue
        const gain = weight / total - (group.degree * groups.get(b).degree) / (total * total)
        if (gain > 0 && (!best || gain > best.gain)) best = { a, b, gain }
      }
    }
    if (!best) return [...groups.values()].map((group) => group.members)

    const into = groups.get(best.a)
    const from = groups.get(best.b)
    into.members.push(...from.members)
    into.degree += from.degree
    for (const [other, weight] of from.near) {
      if (other === best.a) continue
      into.near.set(other, (into.near.get(other) ?? 0) + weight)
      const back = groups.get(other).near
      back.set(best.a, (back.get(best.a) ?? 0) + weight)
      back.delete(best.b)
    }
    into.near.delete(best.b)
    groups.delete(best.b)
  }
}

/**
 * How strongly a group of tables belongs with another: direct foreign keys, plus
 * shared hubs. A hub shared with everybody says little, so it counts for less.
 */
function affinity(members, other, graph, hubs) {
  const inOther = new Set(other)
  let score = 0
  for (const id of members) {
    for (const [near, weight] of graph.get(id)) {
      if (inOther.has(near)) score += weight
      else if (hubs.has(near)) {
        const shared = other.filter((o) => graph.get(o).has(near)).length
        score += (weight * shared) / graph.get(near).size ** 2
      }
    }
  }
  return score
}

/** "PAPER_VERSION" and "paperVersion" both give ["paper", "version"]. */
const words = (name) => name.replace(/([a-z0-9])([A-Z])/g, '$1 $2').split(/[^A-Za-z0-9]+/).filter(Boolean).map((w) => w.toLowerCase())
const sentence = (parts) => parts.join(' ').replace(/^./, (c) => c.toUpperCase())

/** A shared first word if most members have it, else the most connected table. */
function nameOf(members, graph, names) {
  const counts = new Map()
  for (const id of members) {
    const first = words(names.get(id))[0]
    if (first?.length >= 3) counts.set(first, (counts.get(first) ?? 0) + 1)
  }
  const [prefix, count] = [...counts].sort((a, b) => b[1] - a[1])[0] ?? [null, 0]
  if (count >= 3 && count >= members.length * 0.6) return `${sentence([prefix])} module`
  return `${sentence(words(names.get(members[0])))} module`
}

/** Returns [{ id, name, tables: [tableId] }], core first, then by size. */
export function clusterTables(tables, links) {
  const names = new Map(tables.map((table) => [table.id, table.name]))
  const graph = adjacency([...names.keys()], links)
  const hubs = new Set(findHubs(graph))
  const unrelated = [...graph].filter(([, near]) => !near.size).map(([id]) => id)
  const rest = new Set([...graph.keys()].filter((id) => !hubs.has(id) && graph.get(id).size))
  let groups = communities(rest, graph, Math.max(8, Math.ceil(tables.length * MAX_SHARE)))

  // Merge the smallest group into whichever it belongs with, until none is tiny.
  const stranded = []
  for (;;) {
    groups.sort((a, b) => a.length - b.length || a[0].localeCompare(b[0]))
    const small = groups[0]
    if (!small || small.length > TINY) break
    groups = groups.slice(1)
    let target = null
    let score = 0
    for (const other of groups) {
      // Smaller groups win ties, which keeps sizes even.
      const value = affinity(small, other, graph, hubs) / Math.sqrt(other.length)
      if (value > score) [target, score] = [other, value]
    }
    if (target) target.push(...small)
    else stranded.push(...small)
  }
  // Tables that only reach hubs, with no module sharing them, belong to the core.
  const core = [...hubs, ...stranded]

  const degree = (id) => graph.get(id).size
  const byDegree = (a, b) => degree(b) - degree(a) || a.localeCompare(b)
  const used = new Set()
  const modules = groups
    .map((members) => [...members].sort(byDegree))
    .sort((a, b) => b.length - a.length || a[0].localeCompare(b[0]))
    .map((members, index) => {
      let name = nameOf(members, graph, names)
      if (used.has(name)) name = `${name.replace(/ module$/, '')} and ${words(names.get(members[1] ?? members[0])).join(' ')} module`
      used.add(name)
      return { id: `module-${index + 1}`, name, tables: members }
    })

  return [
    ...(core.length ? [{ id: CORE, name: 'Core / shared', tables: core.sort(byDegree) }] : []),
    ...modules,
    ...(unrelated.length ? [{ id: UNRELATED, name: 'Unrelated tables', tables: unrelated.sort() }] : []),
  ]
}
