// Where each card is drawn: the automatic position, unless the user dragged it.
// Expanding a card pushes the cards below it down, so nothing overlaps.
import { boundingBox, BOX_PADDING } from './clusterLayout.js'
import { cardHeight } from './graph.js'

const GAP = 24

export function placeCards(cards, autoPositions, draggedPositions, expanded) {
  const placed = {}
  // Cards that changed size or moved are the only ones allowed to push others.
  const pushers = []
  const order = [...cards].sort((a, b) => autoPositions[a.id].y - autoPositions[b.id].y)
  for (const card of order) {
    const isExpanded = !!expanded[card.id]
    const height = cardHeight(card, isExpanded)
    const dragged = draggedPositions[card.id]
    const base = dragged ?? autoPositions[card.id]
    let y = base.y
    if (!dragged) {
      for (const other of pushers) {
        const sideBySide = base.x >= other.x + other.width || other.x >= base.x + card.width
        const above = autoPositions[other.id].y < autoPositions[card.id].y
        if (!sideBySide && above) y = Math.max(y, other.y + other.height + GAP)
      }
    }
    placed[card.id] = { x: base.x, y }
    if (isExpanded || y !== base.y) pushers.push({ id: card.id, x: base.x, y, width: card.width, height })
  }
  return placed
}

const FRAME_GAP = 24

/**
 * placeCards for a diagram grouped into modules: a module that grows also pushes
 * the frames below it down, so frames never run into each other.
 */
export function placeModules(cards, autoPositions, draggedPositions, expanded, clusters) {
  const byId = new Map(cards.map((card) => [card.id, card]))
  const modules = clusters.map((cluster) => {
    const members = cluster.tables.map((id) => byId.get(id))
    const placed = placeCards(members, autoPositions, draggedPositions, expanded)
    // A card dragged far away stretches its frame, but must not shove other modules.
    const still = members.filter((card) => !draggedPositions[card.id])
    const frame = still.length
      ? boundingBox(still.map((card) => ({ ...placed[card.id], width: card.width, height: cardHeight(card, !!expanded[card.id]) })))
      : null
    return { placed, still, frame }
  })

  const positions = Object.assign({}, ...modules.map((module) => module.placed))
  const settled = []
  const framed = modules.filter((module) => module.frame).sort((a, b) => a.frame.y - b.frame.y)
  for (const { still, frame } of framed) {
    const box = {
      x: frame.x - BOX_PADDING.side,
      y: frame.y - BOX_PADDING.top,
      width: frame.width + BOX_PADDING.side * 2,
      height: frame.height + BOX_PADDING.top + BOX_PADDING.bottom,
    }
    let y = box.y
    for (const above of settled) {
      const beside = box.x >= above.x + above.width || above.x >= box.x + box.width
      if (!beside) y = Math.max(y, above.y + above.height + FRAME_GAP)
    }
    for (const card of still) positions[card.id] = { x: positions[card.id].x, y: positions[card.id].y + (y - box.y) }
    settled.push({ ...box, y })
  }
  return positions
}
