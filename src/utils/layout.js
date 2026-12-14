// Automatic layout with ELK's layered algorithm. Parents are placed before their
// children, and edges are routed orthogonally around the cards.
import { cardHeight, rowCenter } from './graph.js'

const SHARED_OPTIONS = {
  'elk.algorithm': 'layered',
  'elk.direction': 'RIGHT',
  'elk.edgeRouting': 'ORTHOGONAL',
  'elk.spacing.nodeNode': '32',
  'elk.spacing.edgeNode': '16',
  'elk.spacing.edgeEdge': '8',
  'elk.layered.spacing.nodeNodeBetweenLayers': '96',
  'elk.layered.spacing.edgeNodeBetweenLayers': '24',
  'elk.layered.spacing.edgeEdgeBetweenLayers': '8',
  'elk.separateConnectedComponents': 'true',
}

// Chosen by measurement. The first set gives fewer crossings and a compact shape,
// but its cost grows steeply: 19 s at 150 tables, against 0.3 s for the second.
const QUALITY_OPTIONS = {
  'elk.layered.thoroughness': '20',
  'elk.layered.nodePlacement.strategy': 'NETWORK_SIMPLEX',
  'elk.layered.layering.strategy': 'COFFMAN_GRAHAM',
  'elk.layered.layering.coffmanGraham.layerBound': '5',
}
const FAST_OPTIONS = {
  'elk.layered.thoroughness': '5',
  'elk.layered.nodePlacement.strategy': 'BRANDES_KOEPF',
  'elk.layered.layering.strategy': 'NETWORK_SIMPLEX',
}
const LARGE_SCHEMA = 90

export function toElkGraph(cards, links, options = {}) {
  const byId = new Map(cards.map((card) => [card.id, card]))
  const ports = new Map(cards.map((card) => [card.id, new Map()]))
  // One port per column and side, so edges leave and arrive at the column's row.
  const port = (tableId, column, side) => {
    const card = byId.get(tableId)
    const id = `${tableId}|${column}|${side}`
    ports.get(tableId).set(id, {
      id,
      width: 0,
      height: 0,
      x: side === 'EAST' ? card.width : 0,
      y: rowCenter(card, column, false),
      layoutOptions: { 'elk.port.side': side },
    })
    return id
  }
  const edges = links.map((link) => ({
    id: link.id,
    sources: [port(link.parent, link.parentColumn, 'EAST')],
    targets: [port(link.child, link.childColumn, 'WEST')],
  }))
  const children = cards.map((card) => ({
    id: card.id,
    width: card.width,
    height: cardHeight(card, false),
    ports: [...ports.get(card.id).values()],
    layoutOptions: { 'elk.portConstraints': 'FIXED_POS' },
  }))
  const tuning = cards.length > LARGE_SCHEMA ? FAST_OPTIONS : QUALITY_OPTIONS
  return { id: 'root', layoutOptions: { ...SHARED_OPTIONS, ...tuning, ...options }, children, edges }
}

/** Returns { positions: {tableId: {x, y}}, routes: {linkId: [points]} }. */
export async function computeLayout(elk, cards, links, options) {
  const result = await elk.layout(toElkGraph(cards, links, options))
  const positions = Object.fromEntries(result.children.map((node) => [node.id, { x: node.x, y: node.y }]))
  const routes = {}
  for (const edge of result.edges) {
    const section = edge.sections?.[0]
    if (section) routes[edge.id] = [section.startPoint, ...(section.bendPoints ?? []), section.endPoint]
  }
  return { positions, routes, width: result.width, height: result.height }
}
