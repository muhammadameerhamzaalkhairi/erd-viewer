// Ranking and grouping of the Ctrl+K search.
import assert from 'node:assert/strict'
import test from 'node:test'
import { buildCatalog } from '../../src/data/catalog.js'
import { buildSearchIndex, search } from '../../src/utils/search.js'
import { parseSql } from '../parser/parse.js'

const index = buildSearchIndex(
  buildCatalog(
    parseSql(`
CREATE TABLE dbo.old_order (id int PRIMARY KEY, note int);
CREATE TABLE dbo.orders (id int PRIMARY KEY, order_date date);
CREATE TABLE dbo.[order] (id int PRIMARY KEY);
GO
CREATE VIEW dbo.vw_orders AS SELECT * FROM dbo.orders;
GO
`),
  ),
)
const labels = (query, group) => search(index, query).find((g) => g.group === group)?.entries.map((e) => e.label) ?? []

test('exact names come first, then prefixes, then words inside', () => {
  assert.deepEqual(labels('order', 'table'), ['order', 'orders', 'old_order'])
  assert.deepEqual(labels('ORDER', 'view'), ['vw_orders'])
})

test('columns are found by name or as table.column', () => {
  assert.deepEqual(labels('date', 'column'), ['order_date'])
  const [entry] = search(index, 'orders.id').find((g) => g.group === 'column').entries
  assert.equal(entry.detail, 'orders')
  // The column part may be any piece of the name.
  assert.deepEqual(labels('orders.date', 'column'), ['order_date'])
})

test('long groups are cut short but keep their total', () => {
  const group = search(index, 'id', 2).find((g) => g.group === 'column')
  assert.equal(group.entries.length, 2)
  assert.equal(group.total, 3)
})

test('an empty query finds nothing', () => {
  assert.deepEqual(search(index, '  '), [])
})
