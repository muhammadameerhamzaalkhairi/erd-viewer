// Turns schema.json into card and edge descriptions. Sizes are fixed numbers so
// that the layout engine and the rendered cards always agree.

import { adjacency, clusterTables, findHubs } from './cluster.js'

export const HEADER_HEIGHT = 36
export const ROW_HEIGHT = 24
export const TOGGLE_HEIGHT = 24
export const BORDER = 1
const COLLAPSE_ABOVE = 8 // tables with more columns start collapsed
const PREVIEW_ROWS = 5 // shown when a long table has no keys at all
const MIN_WIDTH = 224
const MAX_WIDTH = 344
const CHAR_WIDTH = 6.7 // JetBrains Mono at 11px

const snap = (value) => Math.ceil(value / 8) * 8

function cardModel(table, defaultSchema, referenced) {
  // A column another table points at must stay visible, or its line has no row to reach.
  const isKey = (column) => column.primaryKey || column.foreignKey || referenced.has(column.name)
  const collapsible = table.columns.length > COLLAPSE_ABOVE
  let columns = table.columns
  let collapsedCount = columns.length
  if (collapsible) {
    // Keys go first so that rows do not move when the card is expanded.
    const rank = (column) => (column.primaryKey ? 0 : column.foreignKey ? 1 : referenced.has(column.name) ? 2 : 3)
    columns = [...table.columns].sort((a, b) => rank(a) - rank(b))
    collapsedCount = columns.filter(isKey).length || PREVIEW_ROWS
  }
  const longestRow = Math.max(...columns.map((c) => c.name.length + c.type.length))
  const width = Math.min(MAX_WIDTH, Math.max(MIN_WIDTH, snap(longestRow * CHAR_WIDTH + 80), snap(table.name.length * 8 + 48)))
  return {
    id: table.id,
    name: table.name,
    // The schema prefix is only shown when it says something.
    schema: table.schema && table.schema !== defaultSchema ? table.schema : null,
    columns,
    collapsible,
    collapsedCount,
    width,
    referenced: [...referenced],
  }
}

export const visibleColumns = (card, expanded) => (expanded ? card.columns : card.columns.slice(0, card.collapsedCount))

export const cardHeight = (card, expanded) =>
  HEADER_HEIGHT + visibleColumns(card, expanded).length * ROW_HEIGHT + (card.collapsible ? TOGGLE_HEIGHT : 0) + BORDER * 2

/** Vertical centre of a column's row; the header if the column is hidden. */
export function rowCenter(card, columnName, expanded) {
  const index = visibleColumns(card, expanded).findIndex((c) => c.name === columnName)
  if (index === -1) return BORDER + HEADER_HEIGHT / 2
  return BORDER + HEADER_HEIGHT + index * ROW_HEIGHT + ROW_HEIGHT / 2
}

export function buildGraph(schema) {
  const defaultSchema = { tsql: 'dbo', postgres: 'public' }[schema.dialect] ?? null
  const referenced = new Map(schema.tables.map((table) => [table.id, new Set()]))
  for (const { to } of schema.relationships) for (const column of to.columns) referenced.get(to.table)?.add(column)
  const cards = schema.tables.map((table) => cardModel(table, defaultSchema, referenced.get(table.id)))
  // "parent" is the referenced table, "child" the table holding the foreign key.
  const links = schema.relationships.map((relationship) => ({
    id: relationship.id,
    parent: relationship.to.table,
    parentColumn: relationship.to.columns[0],
    child: relationship.from.table,
    childColumn: relationship.from.columns[0],
    parentColumns: relationship.to.columns,
    childColumns: relationship.from.columns,
    oneToOne: relationship.cardinality === '1:1',
  }))
  // Saved positions are only reused for the same set of tables.
  let hash = 0
  for (const char of cards.map((c) => c.id).join('|')) hash = (hash * 31 + char.charCodeAt(0)) | 0
  const clusters = clusterTables(cards, links)
  const clusterOf = new Map(clusters.flatMap((cluster) => cluster.tables.map((id) => [id, cluster.id])))
  const hubs = new Set(findHubs(adjacency(cards.map((card) => card.id), links)))
  for (const link of links) {
    link.cross = clusterOf.get(link.parent) !== clusterOf.get(link.child)
    link.hub = hubs.has(link.parent) || hubs.has(link.child)
  }
  return { cards, links, clusters, fingerprint: (hash >>> 0).toString(36) }
}

const OVERVIEW_MAX_FONT = 34
const OVERVIEW_CHAR_EM = 0.66 // Inter semibold capitals

/**
 * The large name shown when zoomed out: split at underscores into the lines
 * that give the biggest text still fitting inside the card.
 */
export function overviewLabel(name, width, height) {
  const parts = name.split(/(?<=_)/)
  let best = { lines: [name], size: 0 }
  for (let limit = Math.max(...parts.map((p) => p.length)); limit <= name.length; limit++) {
    const lines = []
    for (const part of parts) {
      if (lines.length && lines.at(-1).length + part.length <= limit) lines[lines.length - 1] += part
      else lines.push(part)
    }
    const longest = Math.max(...lines.map((line) => line.length))
    const size = Math.floor(Math.min(OVERVIEW_MAX_FONT, (width - 16) / (longest * OVERVIEW_CHAR_EM), (height - 8) / (lines.length * 1.15)))
    if (size > best.size) best = { lines, size }
  }
  return best
}

/** The table and everything within `depth` foreign keys of it, either way. */
export function neighbourhood(links, tableId, depth) {
  const found = new Set([tableId])
  let edge = [tableId]
  for (let level = 0; level < depth; level++) {
    const next = []
    for (const link of links) {
      for (const [from, to] of [[link.parent, link.child], [link.child, link.parent]]) {
        if (edge.includes(from) && !found.has(to)) {
          found.add(to)
          next.push(to)
        }
      }
    }
    edge = next
  }
  return found
}
