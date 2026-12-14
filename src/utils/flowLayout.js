// Left-to-right diagram of one endpoint: the call tree, then the procedures and
// tables in a last column. A method with its own queries gets a row to itself, so
// its lines run straight across without passing under other boxes.

export const FLOW = { methodWidth: 200, resourceWidth: 216, gap: 32, methodHeight: 44, resourceHeight: 36, rowGap: 8 }

/** The procedures and directly queried tables of one method. */
function resourcesOf(method) {
  const found = new Map()
  for (const query of method.queries) {
    if (query.procedure) {
      found.set(`procedure:${query.procedure}`, { kind: 'procedure', id: query.procedure, writes: query.writes, reads: query.reads })
      continue
    }
    for (const [ids, access] of [[query.reads, 'read'], [query.writes, 'write']]) {
      for (const id of ids) {
        const key = `table:${id}`
        const known = found.get(key) ?? { kind: 'table', id, read: false, write: false }
        known[access] = true
        found.set(key, known)
      }
    }
  }
  return found
}

export function flowLayout(chain, methods) {
  const { methodWidth, resourceWidth, gap, methodHeight, resourceHeight, rowGap } = FLOW
  const nodes = []
  const edges = []
  const resources = new Map()
  let cursor = 0
  let deepest = 0

  const walk = (step, depth) => {
    const method = methods[step.method]
    const node = { key: `method:${step.method}`, kind: depth ? 'method' : 'endpoint', method, x: depth * (methodWidth + gap), y: cursor }
    nodes.push(node)
    deepest = Math.max(deepest, depth)

    let added = 0
    for (const [key, resource] of resourcesOf(method)) {
      let target = resources.get(key)
      if (!target) {
        target = { ...resource, key, y: node.y + added * (resourceHeight + rowGap) }
        resources.set(key, target)
        added++
      } else if (resource.kind === 'table') {
        // One box per table, showing everything the endpoint does to it.
        target.read ||= resource.read
        target.write ||= resource.write
      }
      edges.push({ from: node.key, to: key, write: resource.kind === 'table' && resource.write })
    }

    const ownRow = method.queries.length > 0 || !step.children.length
    if (ownRow) cursor += Math.max(methodHeight, added * (resourceHeight + rowGap) - rowGap) + rowGap
    for (const child of step.children) {
      edges.push({ from: node.key, to: `method:${child.method}`, write: false })
      walk(child, depth + 1)
    }
  }
  walk(chain, 0)

  const x = (deepest + 1) * (methodWidth + gap)
  for (const resource of resources.values()) nodes.push({ ...resource, x })
  for (const node of nodes) {
    const isResource = node.kind === 'table' || node.kind === 'procedure'
    node.width = isResource ? resourceWidth : methodWidth
    node.height = isResource ? resourceHeight : methodHeight
  }
  const bottom = Math.max(...nodes.map((n) => n.y + n.height))
  return { nodes, edges, width: resources.size ? x + resourceWidth : x - gap, height: bottom }
}
