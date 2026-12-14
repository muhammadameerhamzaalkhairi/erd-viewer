// Modules and their layout, on a made-up schema.
import assert from 'node:assert/strict'
import test from 'node:test'
import ELK from 'elkjs'
import { CORE, UNRELATED } from '../../src/utils/cluster.js'
import { boundingBox, computeClusterLayout } from '../../src/utils/clusterLayout.js'
import { buildGraph, cardHeight } from '../../src/utils/graph.js'
import { placeModules } from '../../src/utils/positions.js'
import { edgeTone } from '../../src/utils/highlight.js'
import { parseSql } from '../parser/parse.js'

// "person" is referenced by every table; two chains hang off it, one table stands alone.
const chain = (prefix) =>
  [0, 1, 2, 3, 4]
    .map((i) => `CREATE TABLE dbo.${prefix}_${i} (id int PRIMARY KEY, owner int REFERENCES dbo.person${i ? `, up int REFERENCES dbo.${prefix}_${i - 1}` : ''});`)
    .join('\n')
const graph = buildGraph(parseSql(`CREATE TABLE dbo.person (id int PRIMARY KEY);\n${chain('order')}\n${chain('stock')}\nCREATE TABLE dbo.log (id int PRIMARY KEY);`))
const members = (cluster) => cluster.tables.map((id) => id.replace('dbo.', '')).sort()

test('the hub goes to the core and the chains become their own modules', () => {
  const byId = Object.fromEntries(graph.clusters.map((c) => [c.id, c]))
  assert.deepEqual(members(byId[CORE]), ['person'])
  assert.deepEqual(members(byId[UNRELATED]), ['log'])
  const names = graph.clusters.map((c) => c.name)
  assert.ok(names.includes('Order module') && names.includes('Stock module'), names.join())
  assert.equal(graph.clusters.flatMap((c) => c.tables).length, graph.cards.length)
})

test('every table lands in exactly one place and nothing overlaps', async () => {
  const { positions, routes } = await computeClusterLayout(new ELK(), graph.cards, graph.links, graph.clusters)
  const boxes = graph.cards.map((card) => ({ ...positions[card.id], width: card.width, height: cardHeight(card, false) }))
  for (const [i, a] of boxes.entries()) {
    for (const b of boxes.slice(i + 1)) {
      assert.ok(a.x + a.width <= b.x || b.x + b.width <= a.x || a.y + a.height <= b.y || b.y + b.height <= a.y)
    }
  }
  // Lines inside a module are routed; lines between modules are drawn directly.
  for (const link of graph.links) assert.equal(!!routes[link.id], !link.cross)
  assert.ok(boundingBox(boxes).width > 0)
})

test('expanding cards moves whole modules apart, and only then', async () => {
  // Long tables in two modules stacked one above the other.
  const columns = ['id', 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i'].map((name) => ({ name, primaryKey: name === 'id', foreignKey: false }))
  const cards = ['top', 'bottom'].map((id) => ({ id, columns, collapsible: true, collapsedCount: 1, width: 224 }))
  const clusters = [{ tables: ['top'] }, { tables: ['bottom'] }]
  const auto = { top: { x: 0, y: 0 }, bottom: { x: 0, y: 240 } }
  assert.deepEqual(placeModules(cards, auto, {}, {}, clusters), auto)
  const placed = placeModules(cards, auto, {}, { top: true }, clusters)
  assert.ok(placed.bottom.y >= cardHeight(cards[0], true) + 96)
})

test('the edge mode decides which lines show, and pointing at one always shows it', () => {
  const idle = { hover: null, selection: null, focus: null, hoveredEdge: null }
  const mode = (edgeMode) => ({ ...idle, panels: { edgeMode } })
  const hubLink = graph.links.find((l) => l.hub)
  const inside = graph.links.find((l) => !l.hub && !l.cross)
  assert.equal(edgeTone(mode('smart'), hubLink), 'hidden')
  assert.equal(edgeTone(mode('smart'), inside), null)
  assert.equal(edgeTone(mode('all'), hubLink), null)
  assert.equal(edgeTone(mode('hover'), inside), 'hidden')
  assert.equal(edgeTone({ ...mode('hover'), hoveredEdge: inside.id }, inside), 'lit')
  const onChild = { kind: 'table', id: hubLink.child, dim: true, roles: {} }
  assert.equal(edgeTone({ ...mode('smart'), hover: onChild }, hubLink), 'lit')
})
