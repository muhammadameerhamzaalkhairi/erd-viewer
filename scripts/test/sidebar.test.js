// Sidebar data and SQL colouring, without a browser.
import assert from 'node:assert/strict'
import test from 'node:test'
import { buildCatalog, filterFolders } from '../../src/data/catalog.js'
import { highlightSql } from '../../src/utils/highlightSql.js'
import { parseSql } from '../parser/parse.js'

const sql = `
CREATE TABLE dbo.b (id int PRIMARY KEY);
CREATE TABLE dbo.A (id int PRIMARY KEY);
CREATE TABLE dbo.c (id int PRIMARY KEY);
GO
CREATE VIEW dbo.vw_c AS SELECT id FROM dbo.c;
GO
CREATE PROCEDURE dbo.usp_move AS
  UPDATE dbo.A SET id = id;
  INSERT dbo.b SELECT id FROM dbo.b JOIN dbo.vw_c v ON v.id = b.id;
GO
`
const catalog = buildCatalog(parseSql(sql))

test('folders are alphabetical and ignore case', () => {
  assert.deepEqual(catalog.folders.map((f) => f.title), ['Tables', 'Views', 'Procedures', 'Functions', 'Triggers'])
  assert.deepEqual(catalog.folders[0].items.map((i) => i.label), ['A', 'b', 'c'])
})

test('a routine marks what it reads, writes and reads through a view', () => {
  const item = catalog.byId.get('procedure:dbo.usp_move')
  assert.deepEqual(item.roles, { 'dbo.A': 'write', 'dbo.b': 'both', 'dbo.c': 'via' })
  assert.equal(item.dim, true)
})

test('the filter applies to every folder', () => {
  const found = filterFolders(catalog.folders, ' C ').flatMap((f) => f.items.map((i) => i.label))
  assert.deepEqual(found, ['c', 'vw_c'])
})

test('colouring never changes the text, and ignores keywords inside strings and comments', () => {
  const source = "SELECT 'from x' AS a, [select] FROM t -- delete\nWHERE @id = 1 /* update */"
  const tokens = highlightSql(source)
  assert.equal(tokens.map((t) => t.text).join(''), source)
  assert.deepEqual(tokens.filter((t) => t.type === 'keyword').map((t) => t.text), ['SELECT', 'AS', 'FROM', 'WHERE'])
})
