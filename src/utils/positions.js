// Where each card is drawn: the automatic position, unless the user dragged it.
// Expanding a card pushes the cards below it down, so nothing overlaps.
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
