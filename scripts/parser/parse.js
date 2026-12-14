// Turns SQL text into the schema object. The shape is documented in ../parse-sql.js.
import { isPunct, isWord, readName, sourceText, wordsAt } from './cursor.js'
import { analyze } from './dependencies.js'
import { DEFAULT_SCHEMA, detectDialect } from './dialect.js'
import { moduleAt, readHeader } from './modules.js'
import { Schema } from './schema.js'
import { summarize } from './summary.js'
import { tokenize } from './tokenizer.js'

const lower = (value) => value.toLowerCase()

function splitBatches(tokens) {
  const batches = [[]]
  for (const token of tokens) {
    if (token.type === 'sep') batches.push([])
    else batches.at(-1).push(token)
  }
  return batches.filter((batch) => batch.length)
}

export function parseSql(input) {
  const sql = input.replace(/^﻿/, '').replace(/\r\n?/g, '\n')
  const { dialect, scores, confident } = detectDialect(sql)
  const warnings = []
  const seen = new Set()
  const warn = (code, message, line = null, object = null, level = 'warning') => {
    const key = `${code}|${object}|${message}`
    if (seen.has(key)) return
    seen.add(key)
    warnings.push({ level, code, object, line, message })
  }
  if (!confident) warn('dialect-unsure', 'No dialect-specific syntax found; parsed as PostgreSQL')

  const schema = new Schema(DEFAULT_SCHEMA[dialect], warn)
  const definitions = new Map()

  const defineModule = (tokens, header) => {
    const info = readHeader(sql, tokens, header, dialect)
    if (!info) return warn('unparsed-module', `Could not read the name of a ${header.kind}`, tokens[0].line)
    const key = `${header.kind}:${schema.key(info.name)}`
    const previous = definitions.get(key)
    definitions.set(key, {
      kind: header.kind, info, tokens,
      id: schema.id(info.name),
      sql: sourceText(sql, tokens),
      definitionCount: (previous?.definitionCount ?? 0) + 1,
    })
  }

  const dropModule = (tokens, i) => {
    const kind = { VIEW: 'view', PROCEDURE: 'procedure', PROC: 'procedure', FUNCTION: 'function', TRIGGER: 'trigger' }[tokens[i + 1]?.upper]
    if (!kind) return
    const name = readName(tokens, wordsAt(tokens, i + 2, 'IF', 'EXISTS') ? i + 4 : i + 2)
    if (name) definitions.delete(`${kind}:${schema.key(name)}`)
  }

  /** Applies the table statements in tokens, including ones inside IF/BEGIN. */
  const applyDdl = (tokens) => {
    let i = 0
    while (i < tokens.length) {
      let next = i + 1
      if (wordsAt(tokens, i, 'CREATE', 'TABLE')) next = schema.createTable(sql, tokens, i)
      else if (wordsAt(tokens, i, 'ALTER', 'TABLE')) next = schema.alterTable(sql, tokens, i)
      else if (wordsAt(tokens, i, 'DROP', 'TABLE')) next = schema.dropTable(tokens, i)
      else if (isWord(tokens[i], 'DROP')) dropModule(tokens, i)
      else if (isWord(tokens[i], 'CREATE') && isWord(tokens[i + 1], 'UNIQUE', 'INDEX', 'CLUSTERED', 'NONCLUSTERED')) next = schema.createIndex(tokens, i)
      i = Math.max(next, i + 1)
    }
  }

  for (const batch of splitBatches(tokenize(sql, dialect))) {
    let start = 0
    let depth = 0
    for (let i = 0; i < batch.length; i++) {
      if (isPunct(batch[i], '(')) depth++
      else if (isPunct(batch[i], ')')) depth--
      const header = depth === 0 && moduleAt(batch, i)
      if (!header) continue
      applyDdl(batch.slice(start, i))
      let end = batch.length
      // A view is a single query, so a semicolon ends it even without GO.
      if (header.kind === 'view') {
        const semicolon = batch.findIndex((token, n) => n > i && isPunct(token, ';'))
        if (semicolon !== -1) end = semicolon
      }
      defineModule(batch.slice(i, end), { ...header, nameAt: header.nameAt - i })
      start = end
      i = end - 1
    }
    applyDdl(batch.slice(start))
  }

  const relationships = schema.relationships()

  // All names must be known before any body is analysed.
  const ids = { view: new Map(), procedure: new Map(), function: new Map(), trigger: new Map() }
  for (const [key, definition] of definitions) ids[definition.kind].set(key.slice(definition.kind.length + 1), definition.id)
  const lookup = (map) => (name) => {
    const exact = map.get(schema.key(name))
    if (exact || name.schema) return exact ?? null
    // An unqualified name may refer to an object in another schema.
    const matches = [...map].filter(([key]) => key.endsWith(`.${lower(name.name)}`))
    return matches.length === 1 ? matches[0][1] : null
  }
  const tableIds = new Map([...schema.tables].map(([key, table]) => [key, table.id]))
  const catalog = {
    table: lookup(tableIds), view: lookup(ids.view), procedure: lookup(ids.procedure), function: lookup(ids.function),
  }

  const modules = { view: [], procedure: [], function: [], trigger: [] }
  for (const definition of definitions.values()) {
    const { kind, info, tokens, id } = definition
    let body = tokens.slice(info.bodyAt)
    // PostgreSQL function bodies are quoted strings, so they are tokenized again.
    if (dialect === 'postgres') {
      body = body.flatMap((t) => (t.type === 'string' && t.end - t.start > 4 && sql[t.start] === '$' ? tokenize(t.value, dialect) : [t]))
    }
    const usage = analyze(body, catalog, warn, id)
    const module = {
      id,
      name: info.name.name,
      schema: info.name.schema ?? (schema.defaultSchema || null),
      parameters: info.parameters,
      ...(info.returns && { returns: info.returns }),
      ...(kind === 'trigger' && {
        onTable: info.onTable ? (catalog.table(info.onTable) ?? catalog.view(info.onTable)) : null,
        timing: info.timing,
        events: info.events,
      }),
      ...usage,
      sql: definition.sql,
      line: tokens[0].line,
      definitionCount: definition.definitionCount,
    }
    module.summary = summarize(kind, module)
    modules[kind].push(module)
    if (definition.definitionCount > 1) {
      warn('redefined', `Defined ${definition.definitionCount} times; only the last definition is used`, module.line, id, 'info')
    }
  }
  for (const list of Object.values(modules)) list.sort((a, b) => a.id.localeCompare(b.id))

  addViewReads(modules)

  return {
    formatVersion: 1,
    dialect,
    dialectScores: scores,
    tables: schema.toJSON(),
    relationships,
    views: modules.view,
    procedures: modules.procedure,
    functions: modules.function,
    triggers: modules.trigger,
    usage: buildUsage(schema, modules),
    warnings,
  }
}

/** Adds the tables each object reaches through the views it selects from. */
function addViewReads(modules) {
  const views = new Map(modules.view.map((view) => [view.id, view]))
  const tablesBehind = (viewId, visited) => {
    const view = views.get(viewId)
    if (!view || visited.has(viewId)) return []
    visited.add(viewId)
    return [...view.reads, ...view.usesViews.flatMap((id) => tablesBehind(id, visited))]
  }
  for (const list of Object.values(modules)) {
    for (const module of list) {
      const indirect = module.usesViews.flatMap((id) => tablesBehind(id, new Set()))
      module.readsViaViews = [...new Set(indirect)].filter((id) => !module.reads.includes(id)).sort()
    }
  }
}

function buildUsage(schema, modules) {
  const usage = Object.fromEntries(
    [...schema.tables.values()].map((table) => [table.id, { readBy: [], readViaViewBy: [], writtenBy: [], triggers: [] }]),
  )
  for (const [kind, list] of Object.entries(modules)) {
    for (const module of list) {
      const reference = { kind, id: module.id }
      for (const id of module.reads) usage[id].readBy.push(reference)
      for (const id of module.readsViaViews) usage[id].readViaViewBy.push(reference)
      for (const id of module.writes) usage[id].writtenBy.push(reference)
      if (kind === 'trigger') usage[module.onTable]?.triggers.push(module.id)
    }
  }
  return usage
}
