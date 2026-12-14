// Endpoints seen from the database side: which tables each one lights up, and
// which endpoints use a given table or procedure.

export const accessText = ({ read, write }) => {
  if (!write) return 'read'
  return read ? 'read, write' : 'write'
}

/**
 * Solid marks come from queries in the C# code, dashed ones only through a stored
 * procedure; a filled header means the table is written.
 */
export function endpointRoles({ tables, viaProcedures }) {
  const roles = {}
  for (const id of viaProcedures.read) roles[id] = 'proc'
  for (const id of tables.read) roles[id] = 'read'
  const reads = new Set(Object.keys(roles))
  for (const id of viaProcedures.write) roles[id] = reads.has(id) ? 'both' : 'procwrite'
  for (const id of tables.write) roles[id] = reads.has(id) ? 'both' : 'write'
  return roles
}

/** findRoutine(id) gives the catalog item of a procedure, to follow what it calls. */
export function indexUsage(items, findRoutine) {
  const byTable = new Map()
  const byProcedure = new Map()
  const push = (map, id, entry) => {
    if (!map.has(id)) map.set(id, [])
    map.get(id).push(entry)
  }

  for (const item of items) {
    const { tables, viaProcedures, procedures } = item.object
    const reads = new Set([...tables.read, ...viaProcedures.read])
    const writes = new Set([...tables.write, ...viaProcedures.write])
    for (const id of new Set([...reads, ...writes])) push(byTable, id, { item, read: reads.has(id), write: writes.has(id) })

    // Procedures called by the called procedures count too, and say through which.
    const seen = new Set(procedures)
    procedures.forEach((id) => push(byProcedure, id, { item, through: null }))
    const queue = procedures.map((id) => ({ id, through: id }))
    for (const { id, through } of queue) {
      for (const next of findRoutine(id)?.object.calls ?? []) {
        if (seen.has(next)) continue
        seen.add(next)
        push(byProcedure, next, { item, through: findRoutine(through).label })
        queue.push({ id: next, through })
      }
    }
  }
  return { byTable, byProcedure }
}
