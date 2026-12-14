// Rough, repeatable measures of how readable a layout is. Lines are polylines of
// horizontal and vertical segments, so crossings are counted between those.
import { cardHeight } from '../src/utils/graph.js'

const EPSILON = 0.5

function crosses([a, b], [c, d]) {
  const flat = (p, q) => Math.abs(p.y - q.y) < EPSILON
  if (flat(a, b) === flat(c, d)) return false
  const [h, v] = flat(a, b) ? [[a, b], [c, d]] : [[c, d], [a, b]]
  const within = (value, p, q) => value > Math.min(p, q) + EPSILON && value < Math.max(p, q) - EPSILON
  return within(v[0].x, h[0].x, h[1].x) && within(h[0].y, v[0].y, v[1].y)
}

const segments = (points) => points.slice(1).map((point, i) => [points[i], point])

export function measure(cards, positions, lines) {
  const parts = lines.map(segments)
  let crossings = 0
  for (let i = 0; i < parts.length; i++) {
    for (let j = i + 1; j < parts.length; j++) {
      for (const a of parts[i]) for (const b of parts[j]) if (crosses(a, b)) crossings++
    }
  }
  const length = parts.flat().reduce((sum, [a, b]) => sum + Math.abs(a.x - b.x) + Math.abs(a.y - b.y), 0)
  const width = Math.max(...cards.map((c) => positions[c.id].x + c.width)) - Math.min(...cards.map((c) => positions[c.id].x))
  const height = Math.max(...cards.map((c) => positions[c.id].y + cardHeight(c, false))) - Math.min(...cards.map((c) => positions[c.id].y))
  return { crossings, averageLength: Math.round(length / (lines.length || 1)), width: Math.round(width), height: Math.round(height), aspect: +(width / height).toFixed(2) }
}

/** Zoom that fits the whole diagram in a canvas of the given size. */
export const fitZoom = ({ width, height }, viewWidth = 1336, viewHeight = 900) =>
  Math.min(viewWidth / width, viewHeight / height) * 0.96
