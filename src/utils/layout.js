// Automatic layout with ELK's layered algorithm. Parents are placed before their
// children, and edges are routed orthogonally around the cards.
import { cardHeight, rowCenter } from './graph.js'

const SHARED_OPTIONS = {
  'elk.algorithm': 'layered',
  'elk.direction': 'RIGHT',
  'elk.edgeRouting': 'ORTHOGONAL',
  'elk.spacing.nodeNode': '60',
  'elk.spacing.edgeNode': '24',
  'elk.spacing.edgeEdge': '12',
  'elk.layered.spacing.nodeNodeBetweenLayers': '120',
  'elk.layered.spacing.edgeNodeBetweenLayers': '32',
  'elk.layered.spacing.edgeEdgeBetweenLayers': '12',
  'elk.layered.crossingMinimization.strategy': 'LAYER_SWEEP',
  'elk.separateConnectedComponents': 'true',
  // Applies when a group holds tables with no lines between them.
  'elk.aspectRatio': '1.6',
}

// Modules are small, so they can afford a thorough search. The cost grows steeply,
// so a focus view of most of a large schema falls back to the quick settings.
const QUALITY_OPTIONS = {
  'elk.layered.thoroughness': '40',
  'elk.layered.nodePlacement.strategy': 'NETWORK_SIMPLEX',
}
const FAST_OPTIONS = {
  'elk.layered.thoroughness': '5',
  'elk.layered.nodePlacement.strategy': 'BRANDES_KOEPF',
}
const LARGE_GRAPH = 60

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
  const tuning = cards.length > LARGE_GRAPH ? FAST_OPTIONS : QUALITY_OPTIONS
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
