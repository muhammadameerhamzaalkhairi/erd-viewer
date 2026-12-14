// Card sizing and placement, without a browser.
import assert from 'node:assert/strict'
import test from 'node:test'
import { buildGraph, cardHeight, overviewLabel } from '../../src/utils/graph.js'
import { placeCards } from '../../src/utils/positions.js'

const column = (name, primaryKey = false) => ({ name, type: 'int', primaryKey, foreignKey: false })
const longTable = (name) => ({
  id: name, name, schema: null,
  columns: [column('a'), column('id', true), ...Array.from({ length: 10 }, (_, i) => column(`c${i}`))],
})
const { cards } = buildGraph({ tables: ['one', 'two', 'three'].map(longTable), relationships: [] })

test('long tables start collapsed with key columns first', () => {
  assert.equal(cards[0].collapsible, true)
  assert.equal(cards[0].collapsedCount, 1)
  assert.equal(cards[0].columns[0].name, 'id')
})

test('expanding cards pushes the ones below, so nothing overlaps', () => {
  const step = cardHeight(cards[0], false) + 32
  const auto = Object.fromEntries(cards.map((card, i) => [card.id, { x: 0, y: i * step }]))
  const expanded = { one: true, two: true }
  const placed = placeCards(cards, auto, {}, expanded)
  for (let i = 1; i < cards.length; i++) {
    const above = cards[i - 1]
    assert.ok(placed[cards[i].id].y >= placed[above.id].y + cardHeight(above, !!expanded[above.id]))
  }
  assert.deepEqual(placeCards(cards, auto, {}, {}), auto)
})

test('the zoomed-out label fits inside its card', () => {
  const { lines, size } = overviewLabel('PAPER_VERSION_COMMON_TOPIC', 224, 86)
  assert.equal(lines.join(''), 'PAPER_VERSION_COMMON_TOPIC')
  assert.ok(lines.length * size * 1.15 <= 86)
})
