// Prints how readable the automatic layout is, for comparing changes to it.
//   npm run layout:metrics
import { readFileSync } from 'node:fs'
import ELK from 'elkjs'
import { computeClusterLayout } from '../src/utils/clusterLayout.js'
import { directPoints } from '../src/utils/edgePath.js'
import { buildGraph } from '../src/utils/graph.js'
import { fitZoom, measure } from './metrics.js'

const schema = JSON.parse(readFileSync(new URL('../src/data/schema.json', import.meta.url), 'utf8'))
const graph = buildGraph(schema)
const started = Date.now()
const { positions, routes } = await computeClusterLayout(new ELK(), graph.cards, graph.links, graph.clusters)
const elapsed = Date.now() - started

const cards = new Map(graph.cards.map((card) => [card.id, card]))
const node = (id) => ({ position: positions[id], data: { card: cards.get(id), expanded: false } })
const line = (link) => routes[link.id] ?? directPoints(link, node(link.parent), node(link.child))
// "Smart" draws these solid; the rest are faint or hidden until pointed at.
const solid = graph.links.filter((link) => !link.hub && !link.cross)

const all = measure(graph.cards, positions, graph.links.map(line))
const smart = measure(graph.cards, positions, solid.map(line))

console.log(`Modules: ${graph.clusters.length}`)
for (const cluster of graph.clusters) console.log(`  ${cluster.name} (${cluster.tables.length})`)
console.log(`Bounding box: ${all.width} x ${all.height}, aspect ${all.aspect}, fit zoom ${Math.round(fitZoom(all) * 100)}% on a 1336x900 canvas`)
console.log(`All ${graph.links.length} edges: ${all.crossings} crossings, average length ${all.averageLength}`)
console.log(`Smart mode, ${solid.length} solid edges: ${smart.crossings} crossings, average length ${smart.averageLength}`)
console.log(`Layout time: ${elapsed} ms`)
