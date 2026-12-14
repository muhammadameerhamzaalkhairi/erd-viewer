// Console validation report. Returns the number of count mismatches.
import { DIALECT_NAMES } from './dialect.js'

export function printReport(result, expected, source) {
  const { tables, relationships, warnings } = result
  const counts = {
    tables: tables.length,
    columns: tables.reduce((sum, t) => sum + t.columns.length, 0),
    primaryKeys: tables.filter((t) => t.primaryKey).length,
    foreignKeys: relationships.length,
    views: result.views.length,
    procedures: result.procedures.length,
    functions: result.functions.length,
    triggers: result.triggers.length,
  }

  console.log(`Source:  ${source}`)
  const scores = Object.entries(result.dialectScores).map(([name, score]) => `${name} ${score}`).join(', ')
  console.log(`Dialect: ${DIALECT_NAMES[result.dialect]}  (signal scores: ${scores})`)
  console.log(`\n${'Object'.padEnd(14)}${'Parsed'.padStart(8)}${'Check'.padStart(8)}`)
  let mismatches = 0
  for (const [key, value] of Object.entries(counts)) {
    const ok = value === expected[key]
    if (!ok) mismatches++
    console.log(`${key.padEnd(14)}${String(value).padStart(8)}${String(expected[key]).padStart(8)}  ${ok ? 'ok' : 'MISMATCH'}`)
  }

  const oneToOne = relationships.filter((r) => r.cardinality === '1:1').length
  const composite = relationships.filter((r) => r.from.columns.length > 1).length
  const self = relationships.filter((r) => r.from.table === r.to.table).length
  console.log(`\nRelationships: ${oneToOne} are 1:1, ${relationships.length - oneToOne} are 1:N, ${composite} composite, ${self} self-referencing`)

  const connected = new Set(relationships.flatMap((r) => [r.from.table, r.to.table]))
  const isolated = tables.filter((t) => !connected.has(t.id)).map((t) => t.id)
  console.log(`\nTables with no relationships (${isolated.length}): ${isolated.join(', ') || 'none'}`)

  for (const [level, title] of [['warning', 'Warnings'], ['info', 'Notes']]) {
    const list = warnings.filter((w) => w.level === level)
    console.log(`\n${title} (${list.length})${list.length ? ':' : ''}`)
    for (const w of list) {
      const where = [w.object, w.line && `line ${w.line}`].filter(Boolean).join(', ')
      console.log(`  [${w.code}] ${where ? `${where}: ` : ''}${w.message}`)
    }
  }
  return mismatches
}
