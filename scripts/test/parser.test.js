// Small made-up schemas, so the parser is not only proven against one database.
import assert from 'node:assert/strict'
import test from 'node:test'
import { parseSql } from '../parser/parse.js'

const byName = (list, name) => list.find((item) => item.name === name)
const problems = (result) => result.warnings.filter((warning) => warning.level === 'warning')

test('T-SQL: comments, strings, temp tables, CTEs, aliases and composite keys', () => {
  const result = parseSql(`
/* CREATE TABLE dbo.ghost (id int) */
CREATE TABLE dbo.[Parent] ([a] int NOT NULL, b int NOT NULL, note nvarchar(50) DEFAULT (N'DELETE FROM x'), PRIMARY KEY (a, b));
CREATE TABLE dbo.Child (
  id int IDENTITY(1,1) PRIMARY KEY, a int NOT NULL, b int NOT NULL,
  CONSTRAINT FK_Child_Parent FOREIGN KEY (a, b) REFERENCES dbo.Parent (a, b) ON DELETE CASCADE)
CREATE TABLE dbo.Extra (child_id int PRIMARY KEY REFERENCES dbo.Child)
GO
CREATE VIEW dbo.vw_Child AS SELECT * FROM dbo.Child;
GO
CREATE OR ALTER PROC dbo.usp_Work @id int = 0, @name nvarchar(10) OUTPUT AS
BEGIN
  -- INSERT INTO dbo.Child
  CREATE TABLE #tmp (x int);
  DECLARE @t TABLE (x int);
  INSERT INTO #tmp SELECT a FROM @t;
  WITH recent AS (SELECT id FROM dbo.vw_Child) SELECT * FROM recent;
  UPDATE c SET a = 1 FROM dbo.Child c JOIN dbo.Parent p ON p.a = c.a;
  SELECT 'TRUNCATE TABLE dbo.Extra' FROM dbo.Parent AS p, dbo.Extra;
  EXEC dbo.usp_Other;
END
GO
CREATE PROCEDURE dbo.usp_Other AS DELETE FROM dbo.Extra;
GO
`)
  assert.equal(result.dialect, 'tsql')
  assert.deepEqual(result.tables.map((t) => t.name), ['Parent', 'Child', 'Extra'])
  const composite = result.relationships.find((r) => r.name === 'FK_Child_Parent')
  assert.deepEqual(composite.from.columns, ['a', 'b'])
  assert.equal(composite.onDelete, 'CASCADE')
  assert.equal(composite.cardinality, '1:N')
  assert.equal(result.relationships.find((r) => r.from.table === 'dbo.Extra').cardinality, '1:1')
  const work = byName(result.procedures, 'usp_Work')
  assert.deepEqual(work.reads, ['dbo.Extra', 'dbo.Parent'])
  assert.deepEqual(work.writes, ['dbo.Child'])
  assert.deepEqual(work.usesViews, ['dbo.vw_Child'])
  assert.deepEqual(work.readsViaViews, ['dbo.Child'])
  assert.deepEqual(work.calls, ['dbo.usp_Other'])
  assert.deepEqual(work.parameters.map((p) => [p.name, p.direction, p.default]), [['@id', 'in', '0'], ['@name', 'out', null]])
  assert.deepEqual(problems(result), [])
})

test('MySQL: backticks, DELIMITER, ALTER TABLE foreign keys and triggers', () => {
  const result = parseSql(`
CREATE TABLE IF NOT EXISTS \`users\` (\`id\` int unsigned NOT NULL AUTO_INCREMENT, \`email\` varchar(100) COMMENT 'a; b',
  PRIMARY KEY (\`id\`), UNIQUE KEY \`uq_email\` (\`email\`)) ENGINE=InnoDB;
CREATE TABLE \`orders\` (\`id\` int AUTO_INCREMENT PRIMARY KEY, \`user_id\` int NOT NULL, KEY \`ix\` (\`user_id\`)) ENGINE=InnoDB;
ALTER TABLE \`orders\` ADD CONSTRAINT \`fk_user\` FOREIGN KEY (\`user_id\`) REFERENCES \`users\` (\`id\`) ON UPDATE SET NULL;
DELIMITER //
CREATE PROCEDURE add_order(IN p_user int, OUT p_id int)
BEGIN
  INSERT INTO orders (user_id) SELECT id FROM users WHERE id = p_user; # a comment
  CALL log_it();
END//
CREATE PROCEDURE log_it() BEGIN SELECT 1; END//
CREATE TRIGGER trg_orders AFTER INSERT ON orders FOR EACH ROW BEGIN UPDATE users SET email = email; END//
DELIMITER ;
`)
  assert.equal(result.dialect, 'mysql')
  assert.equal(result.tables.length, 2)
  assert.equal(result.relationships[0].onUpdate, 'SET NULL')
  const addOrder = byName(result.procedures, 'add_order')
  assert.deepEqual(addOrder.reads, ['users'])
  assert.deepEqual(addOrder.writes, ['orders'])
  assert.deepEqual(addOrder.calls, ['log_it'])
  assert.deepEqual(addOrder.parameters.map((p) => p.direction), ['in', 'out'])
  assert.equal(result.triggers[0].onTable, 'orders')
  assert.deepEqual(result.triggers[0].writes, ['users'])
  assert.deepEqual(problems(result), [])
})

test('PostgreSQL: serial, dollar-quoted bodies, casts and EXTRACT ... FROM', () => {
  const result = parseSql(`
CREATE TABLE public.author (id serial PRIMARY KEY, born timestamp with time zone DEFAULT now(), tags text[]);
CREATE TABLE book (id bigserial PRIMARY KEY, author_id integer REFERENCES author (id), title character varying(80) DEFAULT 'x'::text);
CREATE OR REPLACE FUNCTION count_books(p_author integer) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE total integer;
BEGIN
  SELECT count(*), EXTRACT(year FROM born) INTO total FROM book JOIN author ON author.id = book.author_id;
  RETURN total;
END;
$$;
`)
  assert.equal(result.dialect, 'postgres')
  assert.equal(result.relationships.length, 1)
  assert.equal(result.tables[0].columns[0].identity, true)
  assert.deepEqual(result.functions[0].reads, ['public.author', 'public.book'])
  assert.deepEqual(problems(result), [])
})

test('unresolved references are reported, not dropped', () => {
  const result = parseSql(`CREATE TABLE dbo.a (id int, b_id int REFERENCES dbo.missing(id));
GO
CREATE PROCEDURE dbo.p AS SELECT * FROM dbo.nowhere; EXEC(@sql);
GO`)
  assert.deepEqual(problems(result).map((w) => w.code).sort(), ['dynamic-sql', 'unresolved-foreign-key', 'unresolved-reference'])
})
