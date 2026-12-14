// Everything the sidebar lists, with the tables each item lights up on the canvas.

const FOLDERS = [
  ['table', 'Tables', 'tables'],
  ['view', 'Views', 'views'],
  ['procedure', 'Procedures', 'procedures'],
  ['function', 'Functions', 'functions'],
  ['trigger', 'Triggers', 'triggers'],
]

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

export function buildCatalog(schema) {
  const defaultSchema = { tsql: 'dbo', postgres: 'public' }[schema.dialect] ?? null
  const views = new Map(schema.views.map((view) => [view.id, view]))
  const label = (object) => (object.schema && object.schema !== defaultSchema ? `${object.schema}.${object.name}` : object.name)

  const byId = new Map()
  const folders = FOLDERS.map(([kind, title, key]) => {
    const items = schema[key].map((object) => {
      const isTable = kind === 'table'
      const item = {
        key: `${kind}:${object.id}`,
        kind,
        id: object.id,
        label: label(object),
        roles: isTable ? { [object.id]: 'selected' } : tableRoles(object, views),
        // A routine dims everything it does not touch; picking a table does not.
        dim: !isTable,
        module: isTable ? null : object,
      }
      byId.set(item.key, item)
      return item
    })
    items.sort((a, b) => a.label.localeCompare(b.label, 'en', { sensitivity: 'base' }))
    return { kind, title, items }
  })

  /** The item for another routine this one calls. */
  const findRoutine = (id) => byId.get(`procedure:${id}`) ?? byId.get(`function:${id}`) ?? null

  return { folders, byId, findRoutine }
}

export function filterFolders(folders, query) {
  const needle = query.trim().toLowerCase()
  if (!needle) return folders
  return folders.map((folder) => ({
    ...folder,
    items: folder.items.filter((item) => item.label.toLowerCase().includes(needle)),
  }))
}
