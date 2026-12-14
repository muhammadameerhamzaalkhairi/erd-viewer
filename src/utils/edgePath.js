// SVG paths for relationship lines.
import { getSmoothStepPath, Position } from '@xyflow/react'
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
 * Used once a card has moved away from its automatic position, because the
 * routed line no longer fits. Picks the facing sides of the two cards.
 */
export function directPath(link, parent, child) {
  const parentY = parent.position.y + rowCenter(parent.data.card, link.parentColumn, parent.data.expanded)
  const childY = child.position.y + rowCenter(child.data.card, link.childColumn, child.data.expanded)
  const parentLeft = parent.position.x
  const parentRight = parentLeft + parent.data.card.width
  const childLeft = child.position.x
  const childRight = childLeft + child.data.card.width

  let ends
  if (parent.id !== child.id && childLeft >= parentRight) {
    ends = { sourceX: parentRight, sourcePosition: Position.Right, targetX: childLeft, targetPosition: Position.Left }
  } else if (parent.id !== child.id && childRight <= parentLeft) {
    ends = { sourceX: parentLeft, sourcePosition: Position.Left, targetX: childRight, targetPosition: Position.Right }
  } else {
    // Same card or stacked cards: loop around the left side.
    const x = Math.min(parentLeft, childLeft) - LOOP
    return roundedPath([{ x: parentLeft, y: parentY }, { x, y: parentY }, { x, y: childY }, { x: childLeft, y: childY }])
  }
  return getSmoothStepPath({ ...ends, sourceY: parentY, targetY: childY, borderRadius: CORNER })[0]
}
