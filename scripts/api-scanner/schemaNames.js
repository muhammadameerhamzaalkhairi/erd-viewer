// Looks up names from the backend in schema.json, ignoring case and "dbo.".

const bare = (name) => name.replace(/[[\]"`]/g, '').split('.').pop().toLowerCase()
const loose = (name) => bare(name).replace(/_/g, '')
const singular = (name) => name.replace(/ies$/, 'y').replace(/(ses|xes|ches)$/, (m) => m.slice(0, -2)).replace(/s$/, '')

export function schemaNames(schema) {
  const index = (objects) => new Map(objects.map((o) => [bare(o.name), o.id]))
  const maps = {
    table: index(schema.tables),
    view: index(schema.views),
    procedure: index(schema.procedures),
    function: index(schema.functions),
  }
  const exact = Object.fromEntries(
    Object.entries(maps).map(([kind, map]) => [kind, (name) => map.get(bare(typeof name === 'string' ? name : name.name)) ?? null]),
  )

  /** Fallback for an entity with no ToTable: same name without underscores, singular or plural. */
  const similar = (kind, name) => {
    const wanted = singular(loose(name))
    const hits = [...maps[kind]].filter(([key]) => singular(loose(key)) === wanted)
    return hits.length === 1 ? hits[0][1] : null
  }

  const tables = new Map([...schema.tables, ...schema.views].map((t) => [t.id, t]))
  const routines = new Map([...schema.procedures, ...schema.functions, ...schema.views].map((r) => [r.id, r]))

  return {
    ...exact,
    similar,
    object: (id) => tables.get(id),
    routine: (id) => routines.get(id),
    column(id, property) {
      const columns = tables.get(id)?.columns ?? []
      return columns.find((c) => loose(c.name ?? c) === loose(property))?.name ?? null
    },
    relationships: schema.relationships,

    /** Everything a procedure or view touches, following the routines it calls. */
    closure(id) {
      const reads = new Set()
      const writes = new Set()
      const seen = new Set()
      const visit = (next) => {
        const routine = routines.get(next)
        if (!routine || seen.has(next)) return
        seen.add(next)
        routine.reads?.forEach((t) => reads.add(t))
        routine.writes?.forEach((t) => writes.add(t))
        for (const list of [routine.calls, routine.usesViews, routine.writesViews]) list?.forEach(visit)
      }
      visit(id)
      return { reads: [...reads], writes: [...writes] }
    },
  }
}
