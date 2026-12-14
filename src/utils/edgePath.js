// Relationship lines as polylines of horizontal and vertical pieces.
import { rowCenter } from './graph.js'

const CORNER = 4
const LOOP = 32

/** Orthogonal polyline with slightly rounded corners. */
export function roundedPath(points) {
  let path = `M${points[0].x},${points[0].y}`
  for (let i = 1; i < points.length - 1; i++) {
    const [a, b, c] = [points[i - 1], points[i], points[i + 1]]
    const toward = (p) => {
      const length = Math.hypot(p.x - b.x, p.y - b.y) || 1
      const radius = Math.min(CORNER, length / 2)
      return `${b.x + ((p.x - b.x) / length) * radius},${b.y + ((p.y - b.y) / length) * radius}`
    }
    path += ` L${toward(a)} Q${b.x},${b.y} ${toward(c)}`
  }
  const last = points.at(-1)
  return `${path} L${last.x},${last.y}`
}

/**
 * Used between modules, and once a card has moved away from its automatic
 * position. Joins the key column's row to the foreign key's row on the two sides
 * that face each other. A node is { position, data: { card, expanded } }.
 */
export function directPoints(link, parent, child) {
  const parentY = parent.position.y + rowCenter(parent.data.card, link.parentColumn, parent.data.expanded)
  const childY = child.position.y + rowCenter(child.data.card, link.childColumn, child.data.expanded)
  const parentLeft = parent.position.x
  const parentRight = parentLeft + parent.data.card.width
  const childLeft = child.position.x
  const childRight = childLeft + child.data.card.width
  const step = (from, to) => {
    const middle = (from + to) / 2
    return [{ x: from, y: parentY }, { x: middle, y: parentY }, { x: middle, y: childY }, { x: to, y: childY }]
  }

  if (link.parent !== link.child && childLeft >= parentRight) return step(parentRight, childLeft)
  if (link.parent !== link.child && childRight <= parentLeft) return step(parentLeft, childRight)
  // Same card or stacked cards: loop around the left side.
  const x = Math.min(parentLeft, childLeft) - LOOP
  return [{ x: parentLeft, y: parentY }, { x, y: parentY }, { x, y: childY }, { x: childLeft, y: childY }]
}
