// How endpoints look from the database side, and the flow diagram layout.
import assert from 'node:assert/strict'
import test from 'node:test'
import { endpointRoles, indexUsage } from '../../src/data/apiUsage.js'
import { flowLayout } from '../../src/utils/flowLayout.js'

const endpoint = (object) => ({ tables: { read: [], write: [] }, viaProcedures: { read: [], write: [] }, procedures: [], ...object })

test('direct and procedure access get different marks', () => {
  const roles = endpointRoles(endpoint({ tables: { read: ['a', 'b'], write: ['c'] }, viaProcedures: { read: ['d'], write: ['b', 'e'] } }))
  assert.deepEqual(roles, { a: 'read', b: 'both', c: 'write', d: 'proc', e: 'procwrite' })
})

test('usage is indexed by table and by procedure, including nested calls', () => {
  const routines = { p1: { label: 'p1', object: { calls: ['p2'] } }, p2: { label: 'p2', object: { calls: ['p1'] } } }
  const item = { key: 'endpoint:x', object: endpoint({ tables: { read: ['a'], write: [] }, viaProcedures: { read: [], write: ['a'] }, procedures: ['p1'] }) }
  const { byTable, byProcedure } = indexUsage([item], (id) => routines[id])
  assert.deepEqual(byTable.get('a'), [{ item, read: true, write: true }])
  assert.deepEqual(byProcedure.get('p1'), [{ item, through: null }])
  assert.deepEqual(byProcedure.get('p2'), [{ item, through: 'p1' }])
})

test('the flow diagram runs left to right without overlapping boxes', () => {
  const query = (extra) => ({ reads: [], writes: [], ...extra })
  const methods = {
    'C.Get': { queries: [] },
    'S.Do': { queries: [query({ reads: ['a', 'b'] }), query({ procedure: 'p', writes: ['a'] })] },
    'S.Check': { queries: [query({ reads: ['a'] }), query({ writes: ['b'] })] },
  }
  const chain = { method: 'C.Get', children: [{ method: 'S.Do', children: [{ method: 'S.Check', children: [] }] }] }
  const { nodes, edges, width } = flowLayout(chain, methods)

  assert.deepEqual(nodes.map((n) => n.kind).sort(), ['endpoint', 'method', 'method', 'procedure', 'table', 'table'])
  const at = (key) => nodes.find((n) => n.key === key)
  assert.ok(at('method:C.Get').x < at('method:S.Do').x && at('method:S.Do').x < at('method:S.Check').x)
  assert.ok(at('table:a').x > at('method:S.Check').x && width > at('table:a').x)
  // "b" is read by one method and written by another: one box, marked written.
  assert.equal(at('table:b').write, true)
  assert.equal(edges.filter((e) => e.to === 'table:a').length, 2)
  for (const a of nodes) {
    for (const b of nodes) {
      if (a === b) continue
      assert.ok(a.x + a.width <= b.x || b.x + b.width <= a.x || a.y + a.height <= b.y || b.y + b.height <= a.y, `${a.key} overlaps ${b.key}`)
    }
  }
})
