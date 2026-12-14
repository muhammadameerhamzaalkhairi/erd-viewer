// Hover, selection and focus rules, without a browser.
import assert from 'node:assert/strict'
import test from 'node:test'
import { buildCatalog } from '../../src/data/catalog.js'
import { neighbourhood } from '../../src/utils/graph.js'
import { edgeTone, roleOf } from '../../src/utils/highlight.js'
import { parseSql } from '../parser/parse.js'

// a <- b <- c <- d, and e on its own.
const schema = parseSql(`
CREATE TABLE dbo.a (id int PRIMARY KEY);
CREATE TABLE dbo.b (id int PRIMARY KEY, a_id int REFERENCES dbo.a);
CREATE TABLE dbo.c (id int PRIMARY KEY, b_id int REFERENCES dbo.b);
CREATE TABLE dbo.d (id int PRIMARY KEY, c_id int REFERENCES dbo.c);
CREATE TABLE dbo.e (id int PRIMARY KEY);
GO
CREATE PROCEDURE dbo.usp_read AS SELECT * FROM dbo.a; UPDATE dbo.b SET id = id;
GO
`)
const catalog = buildCatalog(schema)
const links = schema.relationships.map((r) => ({ parent: r.to.table, child: r.from.table }))
const table = catalog.table('dbo.b')
const idle = { hover: null, selection: null, focus: null, hoveredEdge: null, panels: { edgeMode: 'all' } }
const line = (parent, child) => ({ id: `${parent}-${child}`, parent: `dbo.${parent}`, child: `dbo.${child}` })

test('neighbourhoods grow one foreign key at a time, in both directions', () => {
  assert.deepEqual([...neighbourhood(links, 'dbo.b', 1)].sort(), ['dbo.a', 'dbo.b', 'dbo.c'])
  assert.equal(neighbourhood(links, 'dbo.b', 2).size, 4)
  assert.equal(neighbourhood(links, 'dbo.e', 3).size, 1)
})

test('hovering a table lights its relatives and dims the rest', () => {
  const state = { ...idle, hover: table }
  assert.deepEqual(['a', 'b', 'c', 'd'].map((t) => roleOf(state, `dbo.${t}`)), ['related', 'hovered', 'related', 'dim'])
  assert.equal(edgeTone(state, line('a', 'b')), 'lit')
  assert.equal(edgeTone(state, line('c', 'd')), 'dim')
})

test('a locked selection wins over hover', () => {
  const state = { ...idle, selection: table, hover: catalog.table('dbo.e') }
  assert.equal(roleOf(state, 'dbo.b'), 'selected')
  assert.equal(roleOf(state, 'dbo.e'), 'dim')
})

test('the focused table dims nothing', () => {
  const state = { ...idle, selection: table, focus: { id: 'dbo.b' } }
  assert.equal(roleOf(state, 'dbo.d'), null)
  assert.equal(edgeTone(state, line('c', 'd')), null)
})

test('table details list both directions and who uses the table', () => {
  const detail = catalog.tableDetail('dbo.b')
  assert.equal(detail.outgoing[0].to.table, 'dbo.a')
  assert.equal(detail.incoming[0].from.table, 'dbo.c')
  assert.deepEqual(detail.writtenBy.map((i) => i.label), ['usp_read'])
})
