// Ranked name search over tables, columns, views and routines.

const GROUPS = [
  ['table', 'Tables'],
  ['column', 'Columns'],
  ['view', 'Views'],
  ['procedure', 'Procedures'],
  ['function', 'Functions'],
  ['trigger', 'Triggers'],
  ['endpoint', 'Endpoints'],
]

export function buildSearchIndex(catalog) {
  const entries = []
  for (const folder of catalog.folders) {
    for (const item of folder.items) {
      entries.push({ key: item.key, group: item.kind, label: item.label, item })
      if (item.kind !== 'table') continue
      for (const column of item.object.columns) {
        entries.push({ key: `${item.key}.${column.name}`, group: 'column', label: column.name, detail: item.label, column: column.name, item })
      }
    }
  }
  for (const item of catalog.apis?.items ?? []) entries.push({ key: item.key, group: 'endpoint', label: item.label, item })
  return entries
}

/** Lower is better: the whole name, its start, the start of a word, anywhere. */
function score(name, needle) {
  const at = name.indexOf(needle)
  if (at < 0) return null
  if (at === 0) return name.length === needle.length ? 0 : 1
  return name.includes(`_${needle}`) || name.includes(`.${needle}`) ? 2 : 3
}

export function search(index, query, perGroup = 8) {
  const needle = query.trim().toLowerCase()
  if (!needle) return []
  // "table.column" searches columns of the tables whose name matches the first part.
  const dot = needle.lastIndexOf('.')
  const tablePart = needle.slice(0, Math.max(dot, 0))
  const columnPart = needle.slice(dot + 1)
  const found = []
  for (const entry of index) {
    if (tablePart && entry.column) {
      const tableRank = score(entry.detail.toLowerCase(), tablePart)
      const rank = score(entry.label.toLowerCase(), columnPart)
      // The table counts for more, so an exactly named table comes first.
      if (tableRank !== null && rank !== null) found.push({ entry, rank: tableRank * 4 + rank })
      continue
    }
    const rank = score(entry.label.toLowerCase(), needle)
    if (rank !== null) found.push({ entry, rank })
  }
  found.sort((a, b) => a.rank - b.rank || a.entry.label.length - b.entry.label.length || a.entry.key.localeCompare(b.entry.key))

  return GROUPS.map(([group, title]) => {
    const matches = found.filter((match) => match.entry.group === group)
    return { group, title, entries: matches.slice(0, perGroup).map((match) => match.entry), total: matches.length }
  }).filter((result) => result.total)
}
