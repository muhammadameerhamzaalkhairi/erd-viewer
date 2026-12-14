// Everything that can be hovered or picked, with the tables each one lights up,
// and the facts the detail panel shows about it.

const FOLDERS = [
  ['table', 'Tables', 'tables'],
  ['view', 'Views', 'views'],
  ['procedure', 'Procedures', 'procedures'],
  ['function', 'Functions', 'functions'],
  ['trigger', 'Triggers', 'triggers'],
]

/** A table lights itself and every table one foreign key away. */
function neighbourRoles(tableId, relationships) {
  const roles = {}
  for (const { from, to } of relationships) {
    if (from.table === tableId) roles[to.table] = 'related'
    if (to.table === tableId) roles[from.table] = 'related'
  }
  roles[tableId] = 'selected'
  return roles
}

/** { tableId: "read" | "via" | "write" | "both" | "fires" } for a view or routine. */
function tableRoles(module, views) {
  const roles = {}
  const read = (id, role) => (roles[id] = roles[id] === 'write' || roles[id] === 'both' ? 'both' : role)
  const write = (id) => (roles[id] = roles[id] && roles[id] !== 'write' ? 'both' : 'write')

  if (module.onTable) roles[module.onTable] = 'fires'
  for (const id of module.writes) write(id)
  // Writing to a view changes the tables behind it.
  for (const viewId of module.writesViews) views.get(viewId)?.reads.forEach(write)
  for (const id of module.readsViaViews) if (!roles[id]) roles[id] = 'via'
  for (const id of module.reads) read(id, 'read')
  return roles
}

export function buildCatalog(schema, clusters = []) {
  const defaultSchema = { tsql: 'dbo', postgres: 'public' }[schema.dialect] ?? null
  const views = new Map(schema.views.map((view) => [view.id, view]))
  const label = (object) => (object.schema && object.schema !== defaultSchema ? `${object.schema}.${object.name}` : object.name)

  const byId = new Map()
  const folders = FOLDERS.map(([kind, title, key]) => {
    const items = schema[key].map((object) => {
      const isTable = kind === 'table'
      const roles = isTable ? neighbourRoles(object.id, schema.relationships) : tableRoles(object, views)
      const item = {
        key: `${kind}:${object.id}`,
        kind,
        id: object.id,
        label: label(object),
        roles,
        // Dimming with nothing left lit would only make the canvas unreadable.
        dim: Object.keys(roles).length > 0,
        // Where the canvas should look when this item is picked.
        focus: isTable ? [object.id] : Object.keys(roles),
        object,
      }
      byId.set(item.key, item)
      return item
    })
    items.sort((a, b) => a.label.localeCompare(b.label, 'en', { sensitivity: 'base' }))
    return { kind, title, items }
  })

  if (clusters.length) {
    const items = clusters.map((cluster) => {
      const item = {
        key: `cluster:${cluster.id}`,
        kind: 'cluster',
        id: cluster.id,
        label: cluster.name,
        roles: Object.fromEntries(cluster.tables.map((id) => [id, 'member'])),
        dim: true,
        focus: cluster.tables,
        object: cluster,
      }
      byId.set(item.key, item)
      return item
    })
    items.sort((a, b) => a.label.localeCompare(b.label, 'en', { sensitivity: 'base' }))
    folders.unshift({ kind: 'cluster', title: 'Modules', items })
  }

  /** The item for another routine this one calls. */
  const findRoutine = (id) => byId.get(`procedure:${id}`) ?? byId.get(`function:${id}`) ?? null

  const table = (id) => byId.get(`table:${id}`)
  const view = (id) => byId.get(`view:${id}`)

  function tableDetail(id) {
    const usage = schema.usage[id]
    const items = (references) => references.map((r) => byId.get(`${r.kind}:${r.id}`))
    return {
      // The FK side holds the column; "outgoing" means this table refers elsewhere.
      outgoing: schema.relationships.filter((r) => r.from.table === id),
      incoming: schema.relationships.filter((r) => r.to.table === id),
      readBy: items(usage.readBy),
      readViaViewBy: items(usage.readViaViewBy),
      writtenBy: items(usage.writtenBy),
      triggers: usage.triggers.map((triggerId) => byId.get(`trigger:${triggerId}`)),
    }
  }

  return { folders, byId, findRoutine, table, view, tableDetail }
}

export function filterFolders(folders, query) {
  const needle = query.trim().toLowerCase()
  if (!needle) return folders
  return folders.map((folder) => ({
    ...folder,
    items: folder.items.filter((item) => item.label.toLowerCase().includes(needle)),
  }))
}
