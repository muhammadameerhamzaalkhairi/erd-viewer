// The database work done directly inside one method, in source order.
import { closing, is, isId, snippet } from './cursor.js'
import { parser } from './expression.js'
import { createTranslator } from './linq.js'
import { typeName } from './project.js'
import { condition, nested } from './sqlText.js'
import { looksLikeSql, namedProcedure, procedureQuery, sqlQueries } from './sql.js'

const WRITES = new Set(['Add', 'AddAsync', 'AddRange', 'AddRangeAsync', 'Remove', 'RemoveRange', 'Update', 'UpdateRange', 'ExecuteDelete', 'ExecuteDeleteAsync', 'ExecuteUpdate', 'ExecuteUpdateAsync'])
const EXECUTORS = /^(ExecuteSql\w*|SqlQuery\w*|FromSql\w*|SqlCommand|CommandDefinition|Query\w*|Execute\w*)$/

/** First and last token of the statement around i. */
function statement(file, i, [from, to]) {
  const { tokens } = file
  let start = i
  while (start > from) {
    const previous = tokens[start - 1]
    if (is(previous, ';') || is(previous, '{') || is(previous, '}')) break
    start = is(previous, ')') || is(previous, ']') ? file.match[start - 1] : start - 1
  }
  let end = start
  while (end < to && !is(tokens[end], ';') && !is(tokens[end], '{')) {
    end = (is(tokens[end], '(') || is(tokens[end], '[') ? closing(file, end) : end) + 1
    // An object initializer belongs to its statement.
    if (is(tokens[end], '{') && end > i) break
    if (is(tokens[end], '{')) end = closing(file, end) + 1
  }
  if (is(tokens[end], ';')) end++
  return [start, end]
}

/** The variable a result is assigned to, looking left of an expression. */
function assignedTo(file, i) {
  const { tokens } = file
  let j = i - 1
  while (j > 0 && (isId(tokens[j], 'await') || is(tokens[j], '('))) j--
  if (is(tokens[j], '=') || isId(tokens[j], 'in')) return isId(tokens[j - 1]) ? tokens[j - 1].value : null
  return null
}

export function findQueries({ project, model, names, owner, method, vars, skip }) {
  const { file, body } = method
  const { tokens } = file
  const [from, to] = body
  const parse = parser(file)
  const queries = []
  const deferred = new Map()
  const tracked = new Map()
  const objects = new Map()
  const changes = new Map()
  const context = { project, model, names, file, owner, locals: vars.strings, queries: new Map(), usedQueries: new Set(), typeOf: (n) => typeName(vars.typeOf(n) ?? '').name, typeArgument: vars.typeArgument }

  const warn = (code, message, line) => project.warn(code, message, file.path, line)

  const add = (query, at, originalFrom = at) => {
    const [start, end] = statement(file, originalFrom, body)
    queries.push({ ...query, originalCode: snippet(file, start, end), file: file.path, line: tokens[at].line, at })
  }

  /** A translator per statement, so table aliases restart for each query. */
  const translator = () => {
    const linq = createTranslator(context)
    const collect = (sql, extra) => {
      const views = [...linq.touched.views]
      const reads = new Set([...linq.touched.reads, ...views.flatMap((v) => names.closure(v).reads)])
      return { kind: 'linq', sql, views, confidence: 'approximate', writes: [], ...extra, reads: [...reads].filter((t) => !extra?.writes?.includes(t) || extra.alsoRead) }
    }
    return { linq, collect }
  }

  const columnOf = (entity, property) => model.entities.get(entity)?.columns.get(property) ?? property
  const keyOf = (entity, variable) =>
    (model.entities.get(entity)?.key ?? []).map((p) => `${columnOf(entity, p)} = @${variable}_${p}`).join(' AND ') || `1 = 1 /* key of ${entity} unknown */`

  // ---------- writes through the context ----------

  const emitWrite = (name, entity, sql, at) => {
    const id = model.entities.get(entity)?.id
    if (!id) return warn('unresolved-entity', `"${name}" writes "${entity}", which is not mapped to a table`, tokens[at].line)
    add({ kind: 'linq', sql: sql(id), reads: [], writes: [id], views: [], confidence: 'approximate' }, at)
  }

  const insert = (argument, at, set) => {
    let node = argument
    if (node?.kind === 'name' && objects.has(node.name)) node = objects.get(node.name)
    const entity = set ?? (node?.kind === 'new' ? typeName(node.type).name : node?.kind === 'name' ? context.typeOf(node.name) : null)
    const { linq } = translator()
    const members = node?.kind === 'new' ? node.members?.filter((m) => m.name) ?? [] : []
    emitWrite('Add', entity, (table) => {
      if (!members.length) return `INSERT INTO ${table} (/* columns of ${argument?.name ?? 'the entity'} */)`
      const columns = members.map((m) => columnOf(entity, m.name))
      const values = members.map((m) => linq.toValue(linq.evaluate(m.value)))
      return `INSERT INTO ${table} (${columns.join(', ')})\nVALUES (${values.join(', ')})`
    }, at)
  }

  const write = (node, at) => {
    const { object, name, args } = node
    const onContext = object?.kind === 'name' && model.isContext(context.typeOf(object.name))
    const { linq, collect } = translator()
    let set = null
    let state = null
    if (!onContext) {
      const target = linq.evaluate(object)
      if (target.type !== 'query') return false
      state = target.state
      set = state.entity
    }

    if (/^Execute(Delete|Update)/.test(name)) {
      if (!state) return false
      const id = state.table
      const where = state.where.length ? `\nWHERE ${condition(state.where)}` : ''
      if (name.startsWith('ExecuteDelete')) add(collect(`DELETE ${state.alias} FROM ${id} AS ${state.alias}${where}`, { writes: [id] }), at)
      else {
        const assignments = []
        const visit = (call) => {
          if (call?.kind !== 'call') return
          visit(call.object)
          if (call.name !== 'SetProperty') return
          const [property, valueNode] = call.args
          const column = columnOf(set, property?.body?.name)
          const scope = new Map([[valueNode?.params?.[0] ?? '', state.row]])
          scope.state = state
          assignments.push(`${column} = ${linq.toValue(linq.evaluate(valueNode?.kind === 'lambda' ? valueNode.body : valueNode, scope))}`)
        }
        const [setters] = args
        visit(setters?.body?.kind === 'block' ? null : setters?.body)
        add(collect(`UPDATE ${state.alias} SET ${assignments.join(', ') || '/* see C# */'}\nFROM ${id} AS ${state.alias}${where}`, { writes: [id] }), at)
      }
      return true
    }

    if (name.startsWith('Add')) {
      for (const argument of args.slice(0, 1)) insert(argument, at, set)
      return true
    }
    const [argument] = args
    const variable = argument?.kind === 'name' ? argument.name : 'row'
    const entity = set ?? tracked.get(variable) ?? context.typeOf(variable).replace(/^var$/, '')
    const element = entity || tracked.get(variable)
    if (name.startsWith('Remove')) emitWrite(name, element, (table) => `DELETE FROM ${table}\nWHERE ${keyOf(element, variable)}`, at)
    else emitWrite(name, element, (table) => `UPDATE ${table}\nSET /* every column of ${variable} */\nWHERE ${keyOf(element, variable)}`, at)
    return true
  }

  const flushChanges = (at) => {
    for (const [variable, { entity, assignments }] of changes) {
      emitWrite('SaveChanges', entity, (table) => `UPDATE ${table}\nSET ${assignments.join(', ')}\nWHERE ${keyOf(entity, variable)}`, at)
    }
    changes.clear()
  }

  // ---------- reads ----------

  const read = (node, i) => {
    const { linq, collect } = translator()
    const name = assignedTo(file, i)
    // "foreach (var x in ...)" runs the query and names each row.
    const looped = isId(tokens[i - (isId(tokens[i - 1], 'await') ? 2 : 1)], 'in')
    let root = node
    while (root.object) root = root.object
    context.usedQueries.clear()
    const result = linq.evaluate(node)
    // A query used inside another one is a sub-query, not a call of its own.
    for (const used of context.usedQueries) if (used !== root.name) deferred.delete(used)
    if (result.type === 'query') {
      const { state } = result
      if (!state.result) {
        if (name && !looped) {
          context.queries.set(name, state)
          deferred.set(name, { state, at: i, collect })
          return
        }
        state.result = { kind: 'list' }
      }
      deferred.delete(root.name)
      add(collect(linq.select(state), { alsoRead: true }), i)
      const untracked = /AsNoTracking/.test(tokens.slice(node.from, node.to).map((t) => t.value).join(' '))
      if (name && !untracked && !state.items && ['first', 'list'].includes(state.result.kind)) tracked.set(name, state.entity)
    } else if (result.type === 'condition') {
      add(collect(`SELECT CASE WHEN ${result.sql} THEN 1 ELSE 0 END`), i)
    } else if (result.type === 'value' && linq.touched.reads.size + linq.touched.views.size) {
      add(collect(result.sql.startsWith('(') ? result.sql.slice(1, -1).trim().replace(/^ {2}/gm, '') : `SELECT ${result.sql.startsWith('CASE') ? nested(result.sql) : result.sql}`), i)
    }
  }

  // ---------- walk ----------

  for (let i = from; i < to; i++) {
    const token = tokens[i]

    if (token.type === 'str') {
      if (skip.has(i)) continue
      let text = token.value
      for (const hole of token.holes) text = text.replace(`{${hole}}`, `@${hole.replace(/\W+/g, '_')}`)
      const executed = tokens.slice(Math.max(from, i - 5), i).some((t) => EXECUTORS.test(t.value) || t.value === 'CommandText')
      const procedure = namedProcedure(names, text)
      // A name kept in a variable is reported where the variable is used.
      const stored = is(tokens[i - 1], '=') && tokens[i - 2]?.value !== 'CommandText'
      if (procedure && !stored) add(procedureQuery(names, procedure), i)
      else if (looksLikeSql(text, executed)) for (const query of sqlQueries(names, text, (c, m) => warn(c, m, token.line))) add(query, i)
      else if (!stored && /^(dbo\.)?(usp|sp)_\w+$/i.test(text.trim())) warn('unknown-procedure', `"${text.trim()}" is not a procedure in schema.json`, token.line)
      continue
    }
    if (token.type !== 'id') continue

    // The command text held in a variable or parameter.
    const commandText = token.value === 'CommandText' && is(tokens[i + 1], '=') && isId(tokens[i + 2])
    const commandArgument = EXECUTORS.test(token.value) && is(tokens[i + 1], '(') && isId(tokens[i + 2]) && (is(tokens[i + 3], ',') || is(tokens[i + 3], ')'))
    if (commandText || commandArgument) {
      const variable = tokens[i + 2].value
      const values = vars.strings.get(variable) ?? []
      for (const text of values) {
        const procedure = namedProcedure(names, text)
        if (procedure) add(procedureQuery(names, procedure), i)
        else if (looksLikeSql(text, true)) for (const query of sqlQueries(names, text, (c, m) => warn(c, m, token.line))) add(query, i)
        else warn('unknown-procedure', `"${text}" is not a procedure in schema.json`, token.line)
      }
      if (!values.length && commandText) warn('dynamic-sql', `The command text "${variable}" is not known by reading the code`, token.line)
    }

    if (/^SaveChanges(Async)?$/.test(token.value) && is(tokens[i + 1], '(')) flushChanges(i)

    // "row.Column = value" on a tracked entity.
    if (tracked.has(token.value) && is(tokens[i + 1], '.') && ['=', '+=', '-='].some((op) => is(tokens[i + 3], op))) {
      const entity = tracked.get(token.value)
      const column = model.entities.get(entity)?.columns.get(tokens[i + 2].value)
      if (column) {
        let end = i + 3
        while (end < to && !is(tokens[end], ';')) end = (is(tokens[end], '(') || is(tokens[end], '[') || is(tokens[end], '{') ? closing(file, end) : end) + 1
        const node = parse.assignment(i, end)
        const { linq } = translator()
        if (!changes.has(token.value)) changes.set(token.value, { entity, assignments: [] })
        const value = node.kind === 'assign' ? linq.toValue(linq.evaluate(node.value)) : '?'
        changes.get(token.value).assignments.push(`${column} = ${node.op === '=' ? '' : `${column} ${node.op?.[0]} `}${value}`)
      }
      continue
    }

    // "var x = new Entity { ... }" kept for a later Add(x).
    if (is(tokens[i + 1], '=') && isId(tokens[i + 2], 'new') && model.entities.has(tokens[i + 3]?.value)) {
      objects.set(token.value, parse.expression(i + 2, statement(file, i, body)[1] - 1))
      continue
    }

    // Query syntax starts with "from", usually inside brackets: (from x in db.X ...).ToListAsync().
    if (token.value === 'from' && (isId(tokens[i + 2], 'in') || isId(tokens[i + 3], 'in'))) {
      const bracketed = is(tokens[i - 1], '(')
      const node = bracketed ? parse.postfix(i - 1, to) : parse.expression(i, statement(file, i, body)[1] - 1)
      let source = i
      while (source < node.to && !isId(tokens[source], 'in')) source++
      const type = context.typeOf(tokens[source + 1]?.value)
      if (type && model.isContext(type)) {
        read(node, node.from)
        i = node.to - 1
        continue
      }
    }

    if (is(tokens[i - 1], '.')) continue
    const type = context.typeOf(token.value)
    const onContext = type && model.isContext(type) && is(tokens[i + 1], '.')
    const onDeferred = context.queries.has(token.value) && (is(tokens[i + 1], '.') || is(tokens[i + 1], ';') || isId(tokens[i - 1], 'in'))
    // "foreach (var x in rows)" over tracked rows.
    if (tracked.has(token.value) && isId(tokens[i - 1], 'in') && isId(tokens[i - 2])) tracked.set(tokens[i - 2].value, tracked.get(token.value))
    if (!onContext && !onDeferred) continue
    if (onContext && isId(tokens[i + 2], 'Database')) continue

    const node = parse.postfix(i, to)
    if (node.kind === 'call' && WRITES.has(node.name) && write(node, i)) i = node.to - 1
    else if (node.kind === 'call' || node.kind === 'member') {
      // "query = query.Where(...)" must build on the earlier query before replacing it.
      read(node, i)
      i = node.to - 1
    } else if (onDeferred && node.kind === 'name') read(node, i)
  }

  for (const [, { state, at, collect }] of deferred) add(collect(translator().linq.select({ ...state, result: { kind: 'list' } }), { alsoRead: true }), at)
  flushChanges(to - 1)

  queries.sort((a, b) => a.at - b.at)
  for (const query of queries) delete query.at
  return queries
}
