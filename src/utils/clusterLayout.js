// Lays out each module on its own with ELK, then arranges the module boxes around
// the core so the whole diagram is roughly as wide as a screen.
import { cardHeight } from './graph.js'
import { computeLayout } from './layout.js'

export const BOX_PADDING = { top: 64, side: 32, bottom: 32 }
const BOX_GAP = 120
const RATIO = 16 / 9

const centre = (box) => ({ x: box.x + box.width / 2, y: box.y + box.height / 2 })
const distance = (a, b) => Math.abs(centre(a).x - centre(b).x) + Math.abs(centre(a).y - centre(b).y)
const clear = (a, b) =>
  a.x + a.width + BOX_GAP <= b.x || b.x + b.width + BOX_GAP <= a.x || a.y + a.height + BOX_GAP <= b.y || b.y + b.height + BOX_GAP <= a.y

export function boundingBox(boxes) {
  const x = Math.min(...boxes.map((b) => b.x))
  const y = Math.min(...boxes.map((b) => b.y))
  return { x, y, width: Math.max(...boxes.map((b) => b.x + b.width)) - x, height: Math.max(...boxes.map((b) => b.y + b.height)) - y }
}

/** Places against each side of each box already down: flush, centred or far end. */
function candidates(placed, size) {
  const spots = []
  for (const p of placed) {
    for (const y of [p.y, p.y + (p.height - size.height) / 2, p.y + p.height - size.height]) {
      spots.push({ x: p.x + p.width + BOX_GAP, y }, { x: p.x - size.width - BOX_GAP, y })
    }
    for (const x of [p.x, p.x + (p.width - size.width) / 2, p.x + p.width - size.width]) {
      spots.push({ x, y: p.y + p.height + BOX_GAP }, { x, y: p.y - size.height - BOX_GAP })
    }
  }
  return spots.map((spot) => ({ ...size, ...spot })).filter((box) => placed.every((other) => clear(box, other)))
}

/**
 * The first box goes in the middle. Each next one is the box most linked to
 * those already placed, put where the picture stays compact and its links short.
 * `weight(a, b)` is the number of foreign keys between two boxes.
 */
export function packBoxes(boxes, weight) {
  const [first, ...rest] = boxes
  const placed = [{ ...first, x: 0, y: 0 }]
  const pull = (box) => placed.reduce((sum, other) => sum + weight(box.id, other.id), 0)

  while (rest.length) {
    rest.sort((a, b) => pull(b) - pull(a) || b.width * b.height - a.width * a.height)
    const next = rest.shift()
    const total = pull(next)
    let best = null
    for (const box of candidates(placed, next)) {
      const frame = boundingBox([...placed, box])
      const size = Math.max(frame.width, frame.height * RATIO)
      const reach = total ? placed.reduce((sum, other) => sum + weight(next.id, other.id) * distance(box, other), 0) / total : 0
      const cost = size + 0.5 * reach + 0.15 * distance(box, placed[0])
      if (!best || cost < best.cost) best = { box, cost }
    }
    placed.push(best.box)
  }
  const { x, y } = boundingBox(placed)
  return new Map(placed.map((box) => [box.id, { ...box, x: box.x - x, y: box.y - y }]))
}

/** The space a module's cards and their lines take, before padding. */
function contentBox(cards, { positions, routes }) {
  const boxes = cards.map((card) => ({ ...positions[card.id], width: card.width, height: cardHeight(card, false) }))
  const points = Object.values(routes).flat().map((point) => ({ ...point, width: 0, height: 0 }))
  return boundingBox([...boxes, ...points])
}

/** Returns { positions, routes } like computeLayout, for the whole diagram. */
export async function computeClusterLayout(elk, cards, links, clusters) {
  const byId = new Map(cards.map((card) => [card.id, card]))
  const clusterOf = new Map(clusters.flatMap((cluster) => cluster.tables.map((id) => [id, cluster.id])))

  const parts = []
  for (const cluster of clusters) {
    const members = cluster.tables.map((id) => byId.get(id))
    const own = links.filter((link) => clusterOf.get(link.parent) === cluster.id && clusterOf.get(link.child) === cluster.id)
    const layout = await computeLayout(elk, members, own)
    const content = contentBox(members, layout)
    parts.push({
      id: cluster.id,
      layout,
      content,
      width: content.width + BOX_PADDING.side * 2,
      height: content.height + BOX_PADDING.top + BOX_PADDING.bottom,
    })
  }

  const between = new Map()
  for (const link of links) {
    const [a, b] = [clusterOf.get(link.parent), clusterOf.get(link.child)]
    if (a === b) continue
    for (const key of [`${a}|${b}`, `${b}|${a}`]) between.set(key, (between.get(key) ?? 0) + 1)
  }
  const boxes = packBoxes(parts.map(({ id, width, height }) => ({ id, width, height })), (a, b) => between.get(`${a}|${b}`) ?? 0)

  const positions = {}
  const routes = {}
  for (const { id, layout, content } of parts) {
    const box = boxes.get(id)
    const dx = box.x + BOX_PADDING.side - content.x
    const dy = box.y + BOX_PADDING.top - content.y
    const move = (point) => ({ x: point.x + dx, y: point.y + dy })
    for (const [tableId, point] of Object.entries(layout.positions)) positions[tableId] = move(point)
    for (const [linkId, points] of Object.entries(layout.routes)) routes[linkId] = points.map(move)
  }
  return { positions, routes }
}
