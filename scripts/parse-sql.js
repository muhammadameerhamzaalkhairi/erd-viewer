// Reads a SQL script and writes src/data/schema.json, then prints a validation report.
//   npm run parse                        (sql/database.sql)
//   node scripts/parse-sql.js in.sql out.json
//
// schema.json (formatVersion 1)
// {
//   formatVersion, dialect: "tsql" | "mysql" | "postgres", dialectScores, source,
//   tables: [{ id, name, schema,
//     columns: [{ name, type, nullable, default, identity, computed, primaryKey, foreignKey, unique }],
//     primaryKey: { name, columns } | null,
//     uniqueConstraints: [{ name, columns }] }],
//   relationships: [{ id, name, from: { table, columns }, to: { table, columns },
//     onDelete, onUpdate, cardinality: "1:1" | "1:N", optional }],     // from = the FK side
//   views | procedures | functions | triggers: [{ id, name, schema, summary,
//     parameters: [{ name, type, direction, default }],
//     reads: [tableId], writes: [tableId],
//     usesViews: [viewId], writesViews: [viewId], readsViaViews: [tableId],
//     calls: [procedureId | functionId],
//     sql, line, definitionCount,
//     returns,                       // functions
//     onTable, timing, events }],    // triggers
//   usage: { tableId: { readBy: [{kind,id}], readViaViewBy: [], writtenBy: [], triggers: [id] } },
//   warnings: [{ level: "warning" | "info", code, object, line, message }]
// }
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { crossCheck, findMissedReferences } from './parser/crossCheck.js'
import { parseSql } from './parser/parse.js'
import { printReport } from './parser/report.js'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const inputPath = resolve(root, process.argv[2] ?? 'sql/database.sql')
const outputPath = resolve(root, process.argv[3] ?? 'src/data/schema.json')

let sql
try {
  sql = readFileSync(inputPath, 'utf8')
} catch (error) {
  console.error(`Cannot read ${inputPath}: ${error.message}`)
  process.exit(1)
}

const result = parseSql(sql)
for (const { module, table } of findMissedReferences(result)) {
  result.warnings.push({
    level: 'warning', code: 'missed-reference', object: module, line: null,
    message: `Mentions ${table} but no read or write was detected`,
  })
}
const { formatVersion, dialect, dialectScores, ...rest } = result
const source = relative(root, inputPath).replaceAll('\\', '/')

mkdirSync(dirname(outputPath), { recursive: true })
writeFileSync(outputPath, `${JSON.stringify({ formatVersion, dialect, dialectScores, source, ...rest }, null, 1)}\n`)

const mismatches = printReport(result, crossCheck(sql), source)
console.log(`\nWrote ${relative(root, outputPath).replaceAll('\\', '/')}`)
if (mismatches) process.exitCode = 1
