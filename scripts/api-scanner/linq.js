// Approximate T-SQL for LINQ on DbSets. It walks the expression tree and keeps a
// "query state"; whatever cannot be translated stays as C# inside a comment.
import { condition, exists, nested, select } from './sqlText.js'
import { textOf } from './cursor.js'

const IGNORED = new Set([
  'AsNoTracking', 'AsNoTrackingWithIdentityResolution', 'AsTracking', 'AsSplitQuery', 'AsSingleQuery', 'AsQueryable',
  'AsEnumerable', 'TagWith', 'IgnoreQueryFilters', 'IgnoreAutoIncludes', 'ConfigureAwait', 'DefaultIfEmpty', 'Cast', 'OfType',
])
const LISTS = new Set(['ToList', 'ToListAsync', 'ToArray', 'ToArrayAsync', 'ToHashSet', 'ToHashSetAsync', 'ToDictionary', 'ToDictionaryAsync', 'ToLookup', 'Load', 'LoadAsync', 'ForEachAsync', 'AsAsyncEnumerable'])
const FIRST = /^(First|Single)(OrDefault)?(Async)?$/
const LAST = /^Last(OrDefault)?(Async)?$/
const AGGREGATES = { Sum: 'SUM', Min: 'MIN', Max: 'MAX', Average: 'AVG' }
const RESERVED = new Set(['as', 'by', 'if', 'in', 'is', 'of', 'on', 'or', 'to'])

const quote = (text) => `N'${text.replace(/'/g, "''")}'`
const value = (sql, extra) => ({ type: 'value', sql, ...extra })
const cond = (sql) => ({ type: 'condition', sql })

/**
 * context: { file, model, project, names, owner (class), locals (string values),
 * queries (deferred query variables) }
 */
export function createTranslator(context) {
  const { file, model, project, names } = context
  const used = new Set()
  const touched = { reads: new Set(), views: new Set() }

  const source = (node) => textOf(file, node.from, node.to).replace(/\s+/g, ' ')
  const comment = (node) => `/* C#: ${source(node).replace(/\*\//g, '* /')} */`

  const newAlias = (name) => {
    const initials = name.split('.').pop().split('_').map((part) => part[0]).join('').toLowerCase() || 't'
    let alias = RESERVED.has(initials) ? `${initials}1` : initials
    for (let n = 2; used.has(alias); n++) alias = initials + n
    used.add(alias)
    return alias
  }

  const tableOf = (entityName) => {
    const entity = model.entities.get(entityName)
    if (entity?.id) (entity.view ? touched.views : touched.reads).add(entity.id)
    return entity?.id ?? entityName
  }

  const entityRow = (entity, alias) => ({ type: 'entity', entity, alias })

  const newState = (entityName) => {
    const table = tableOf(entityName)
    const alias = newAlias(table)
    return {
      entity: entityName, table, alias, row: entityRow(entityName, alias), selectAlias: alias,
      items: null, included: [], lastInclude: null, joins: [], navigations: new Map(),
      where: [], having: [], groupBy: [], orderBy: [], skip: null, take: null, distinct: false, result: null,
    }
  }

  const query = (state) => ({ type: 'query', state })

  const clone = (state) => ({
    ...state,
    items: state.items && [...state.items], included: [...state.included], joins: [...state.joins],
    navigations: new Map(state.navigations), where: [...state.where], having: [...state.having],
    groupBy: [...state.groupBy], orderBy: [...state.orderBy],
  })

  /** Joins a reference navigation once and returns the row it leads to. */
  const join = (state, row, navigation) => {
    const key = `${row.alias}.${navigation}`
    if (state.navigations.has(key)) return state.navigations.get(key)
    const target = model.entities.get(row.entity).navigations.get(navigation).target
    const columns = model.joinColumns(row.entity, navigation)
    const table = tableOf(target)
    const alias = newAlias(table)
    const on = columns?.map((c) => `${alias}.${c.there} = ${row.alias}.${c.here}`).join(' AND ') ?? `1 = 1 /* join of ${navigation} not found */`
    state.joins.push(`${columns?.some((c) => c.optional && isNullable(row.entity, c.here)) ? 'LEFT JOIN' : 'JOIN'} ${table} AS ${alias} ON ${on}`)
    const joined = entityRow(target, alias)
    state.navigations.set(key, joined)
    return joined
  }

  const isNullable = (entityName, column) =>
    !!names.object(model.entities.get(entityName)?.id)?.columns?.find((c) => c.name === column)?.nullable

  /** A query over a collection navigation, correlated with the owning row. */
  const fromCollection = ({ row, navigation }) => {
    const target = model.entities.get(row.entity).navigations.get(navigation).target
    const state = newState(target)
    const columns = model.joinColumns(row.entity, navigation)
    state.where.push(columns?.map((c) => `${state.alias}.${c.there} = ${row.alias}.${c.here}`).join(' AND ') ?? `1 = 1 /* link of ${navigation} not found */`)
    return state
  }

  // ---------- values and conditions ----------

  const toValue = (binding) => {
    if (binding.type === 'value') return binding.sql
    if (binding.type === 'condition') return `CASE WHEN ${binding.sql} THEN 1 ELSE 0 END`
    if (binding.type === 'query') return binding.state.result?.kind === 'exists' ? `CASE WHEN ${exists(binding.state)} THEN 1 ELSE 0 END` : nested(select(binding.state))
    if (binding.type === 'entity') return `${binding.alias}.*`
    if (binding.type === 'group') return toValue(binding.key)
    if (binding.type === 'shape' || binding.type === 'apply') return [...binding.members.values()].map(toValue).join(', ')
    return `${binding.row.alias}.${binding.navigation}`
  }

  const toCondition = (binding) => {
    // "flag ? a : b" as a filter reads better as two alternatives than as a CASE.
    if (binding.choice) {
      const { test, yes, no } = binding.choice
      return condition([condition([test, toCondition(yes)]), condition([`NOT (${test})`, toCondition(no)])], 'OR')
    }
    if (binding.type === 'condition') return binding.sql
    if (binding.type === 'query') {
      return binding.state.result?.kind === 'exists' ? exists(binding.state) : `${toValue(binding)} = 1`
    }
    return `${toValue(binding)} = 1`
  }

  const literal = (node) => {
    if (node.type === 'null') return value('NULL', { isNull: true })
    if (node.type === 'bool') return value(node.value === 'true' ? '1' : '0')
    if (node.type === 'number') return value(node.value)
    // Interpolated text turns its holes into parameters.
    return value(quote(node.value.replace(/\{([^{}]*)\}/g, (m, hole) => (node.holes?.includes(hole) ? `@${hole.replace(/\W+/g, '_')}` : m))), { text: node.value })
  }

  const parameter = (path) => value(`@${path.join('_')}`, { captured: path })

  const constantOf = (owner, name) => {
    const list = project.list(owner, name)
    if (list) return value(`(${list.map(quote).join(', ')})`, { list })
    const field = owner && project.field(owner, name)
    if (!field?.value || !(field.modifiers.includes('const') || field.modifiers.includes('static'))) return null
    const [a, b] = field.value
    const token = field.file.tokens[a]
    if (b - a === 1 && token.type === 'num') return value(token.value)
    const strings = project.strings(field.file, a, b, owner, null)
    return strings.length === 1 ? value(quote(strings[0]), { text: strings[0] }) : null
  }

  const captured = (name, scope) => {
    if (scope.has(name)) return scope.get(name)
    if (context.queries.has(name)) {
      context.usedQueries.add(name)
      return query(clone(context.queries.get(name)))
    }
    if (context.locals.get(name)?.length === 1) return value(quote(context.locals.get(name)[0]))
    return constantOf(context.owner, name) ?? parameter([name])
  }

  const member = (node, scope) => {
    const { object, name } = node
    if (object.kind === 'name' && !scope.has(object.name)) {
      const type = context.typeOf(object.name)
      if (type && model.isContext(type) && model.sets.has(name)) return query(newState(model.sets.get(name)))
      if (object.name === 'DateTime' || object.name === 'DateTimeOffset') {
        if (name === 'UtcNow') return value('SYSUTCDATETIME()')
        if (name === 'Now') return value('SYSDATETIME()')
        if (name === 'Today') return value('CAST(SYSDATETIME() AS date)')
      }
      if (object.name === 'string' && name === 'Empty') return value("N''")
      const holder = project.types.get(object.name)
      if (holder) return constantOf(holder, name) ?? parameter([object.name, name])
    }

    const target = evaluate(object, scope)
    switch (target.type) {
      case 'entity': {
        const entity = model.entities.get(target.entity)
        const navigation = entity?.navigations.get(name)
        if (navigation?.collection) return { type: 'collection', row: target, navigation: name, state: scope.state }
        if (navigation) return join(scope.state, target, name)
        return value(`${target.alias}.${entity?.columns.get(name) ?? name}`, { column: name })
      }
      case 'shape':
      case 'apply':
        return target.members.get(name) ?? value(comment(node))
      case 'group':
        return name === 'Key' ? target.key : value(comment(node))
      case 'collection':
        return name === 'Count' ? toCount(fromCollection(target)) : value(comment(node))
      default:
        if (name === 'Value') return target
        if (name === 'HasValue') return cond(`${toValue(target)} IS NOT NULL`)
        if (target.captured) return parameter([...target.captured, name])
        if (name === 'Length') return value(`LEN(${toValue(target)})`)
        return value(`${toValue(target)}.${name}`)
    }
  }

  const toCount = (state) => {
    state.result = { kind: 'count' }
    return query(state)
  }

  const comparison = (node, scope) => {
    const left = evaluate(node.left, scope)
    const right = evaluate(node.right, scope)
    if (right.isNull || left.isNull) {
      const other = right.isNull ? left : right
      // "row == null" asks whether the joined row exists.
      const sql = other.type === 'entity' ? `${other.alias}.${model.entities.get(other.entity)?.columns.get(model.entities.get(other.entity).key[0]) ?? 'id'}` : toValue(other)
      return cond(`${sql} IS ${node.op === '!=' ? 'NOT ' : ''}NULL`)
    }
    const op = { '==': '=', '!=': '<>' }[node.op] ?? node.op
    return cond(`${toValue(left)} ${op} ${toValue(right)}`)
  }

  const evaluate = (node, scope) => {
    switch (node.kind) {
      case 'literal':
        return literal(node)
      case 'name':
        return captured(node.name, scope)
      case 'member':
        return member(node, scope)
      case 'paren':
        return evaluate(node.value, scope)
      case 'call':
        return call(node, scope)
      case 'lambda':
        return evaluate(node.body, scope)
      case 'query':
        return querySyntax(node, scope)
      case 'unary': {
        const inner = evaluate(node.value, scope)
        if (node.op !== '!') return value(`${node.op}${toValue(inner)}`)
        if (inner.type === 'query' && inner.state.result?.kind === 'exists') {
          return cond(exists({ ...inner.state, result: { kind: 'exists', negated: !inner.state.result.negated } }))
        }
        if (inner.type === 'condition') return cond(`NOT (${inner.sql})`)
        return cond(`${toValue(inner)} = 0`)
      }
      case 'binary': {
        if (node.op === '&&' || node.op === '||') {
          const parts = [node.left, node.right].map((side) => toCondition(evaluate(side, scope)))
          return cond(condition(parts, node.op === '&&' ? 'AND' : 'OR'))
        }
        if (['==', '!=', '<', '>', '<=', '>='].includes(node.op)) return comparison(node, scope)
        const sides = [node.left, node.right].map((side) => toValue(evaluate(side, scope)))
        return value(node.op === '??' ? `COALESCE(${sides.join(', ')})` : sides.join(` ${node.op} `))
      }
      case 'is': {
        const object = toValue(evaluate(node.object, scope))
        const values = node.values.map((v) => toValue(evaluate(v, scope)))
        if (values[0] === 'NULL') return cond(`${object} IS ${node.negated ? 'NOT ' : ''}NULL`)
        return cond(`${object} ${node.negated ? 'NOT ' : ''}IN (${values.join(', ')})`)
      }
      case 'ternary': {
        const test = toCondition(evaluate(node.test, scope))
        const [yes, no] = [evaluate(node.yes, scope), evaluate(node.no, scope)]
        return value(`CASE WHEN ${test} THEN ${toValue(yes)} ELSE ${toValue(no)} END`, { choice: { test, yes, no } })
      }
      case 'new':
        if (!node.members) return node.args.length === 1 ? evaluate(node.args[0], scope) : value(comment(node))
        return { type: 'shape', members: new Map(node.members.map((m, i) => [m.name ?? `column${i + 1}`, evaluate(m.value, scope)])) }
      default:
        return value(comment(node))
    }
  }

  // ---------- method calls ----------

  const bind = (lambda, scope, rows, state) => {
    const inner = new Map(scope)
    lambda.params?.forEach((name, i) => inner.set(name, rows[i] ?? value(name)))
    inner.state = state
    return inner
  }

  /** Runs a lambda against the query's current row. */
  const apply = (lambda, state, scope, row = state.row) =>
    lambda?.kind === 'lambda' ? evaluate(lambda.body, bind(lambda, scope, [row], state)) : value(lambda ? comment(lambda) : '1')

  const where = (state, lambda, scope, negate = false) => {
    const sql = toCondition(apply(lambda, state, scope))
    const list = state.groupBy.length ? state.having : state.where
    list.push(negate ? `NOT (${sql})` : sql)
  }

  /** Projection: becomes the SELECT list and the row later lambdas see. */
  const project_ = (state, lambda, scope) => projectResult(state, apply(lambda, state, scope))

  const projectResult = (state, result) => {
    if (result.type === 'entity') {
      state.items = null
      state.selectAlias = result.alias
      state.row = result
      return
    }
    if (result.type !== 'shape') {
      state.items = [{ sql: toValue(result), name: null }]
      state.row = value(state.items[0].sql)
      return
    }
    state.items = []
    const members = new Map()
    for (const [name, binding] of result.members) {
      // A sub-query returning a whole row cannot sit in the SELECT list.
      if (binding.type === 'query' && !['count', 'aggregate', 'exists'].includes(binding.state.result?.kind) && binding.state.items?.length !== 1) {
        const inner = binding.state
        const columns = inner.items?.map((item) => item.name ?? item.sql.split('.').pop()) ?? []
        state.joins.push(`OUTER APPLY ${nested(select(inner))} AS ${name}`)
        state.items.push({ sql: `${name}.*`, name: null })
        members.set(name, { type: 'apply', members: new Map(columns.map((c) => [c, value(`${name}.${c}`)])) })
        continue
      }
      if (binding.type === 'entity') {
        state.items.push({ sql: `${binding.alias}.*`, name: null })
        members.set(name, binding)
        continue
      }
      const sql = toValue(binding)
      state.items.push({ sql, name: sql.endsWith(`.${name}`) || sql === `@${name}` ? null : name })
      members.set(name, binding)
    }
    state.row = { type: 'shape', members }
  }

  const include = (state, lambda, scope, then) => {
    let row = then ? state.lastInclude : state.row
    if (!row || row.type !== 'entity') return
    let path = []
    if (lambda.kind === 'literal') path = lambda.value.split('.')
    else {
      // "x => x.Paper.CourseExam" and filtered includes such as "x.Items.Where(...)".
      let node = lambda.body
      while (node?.object) {
        if (node.kind === 'member') path.unshift(node.name)
        else path = []
        node = node.object
      }
    }
    for (const navigation of path) {
      const found = model.entities.get(row.entity)?.navigations.get(navigation)
      if (!found) return
      const before = state.joins.length
      if (found.collection) {
        const target = found.target
        const table = tableOf(target)
        const alias = newAlias(table)
        const columns = model.joinColumns(row.entity, navigation)
        state.joins.push(`LEFT JOIN ${table} AS ${alias} ON ${columns?.map((c) => `${alias}.${c.there} = ${row.alias}.${c.here}`).join(' AND ') ?? '1 = 1'}`)
        row = entityRow(target, alias)
      } else row = join(state, row, navigation)
      if (state.joins.length > before) state.joins[before] = state.joins[before].replace(/^JOIN /, 'LEFT JOIN ')
      if (!state.included.includes(row.alias)) state.included.push(row.alias)
    }
    state.lastInclude = row
  }

  /** Join(inner, outerKey, innerKey, result) and GroupJoin. */
  const joinQuery = (state, args, scope, left) => {
    const inner = evaluate(args[0], scope)
    if (inner.type !== 'query' || args.length < 4) {
      state.joins.push(`/* join not translated: ${source(args[0])} */`)
      return
    }
    const other = inner.state
    const keys = (binding) => (binding.type === 'shape' ? [...binding.members.values()] : [binding]).map(toValue)
    const mine = keys(apply(args[1], state, scope))
    const theirs = keys(apply(args[2], other, scope))
    const on = [...mine.map((sql, i) => `${sql} = ${theirs[i]}`), ...other.where]
    state.joins.push(`${left ? 'LEFT JOIN' : 'JOIN'} ${other.table} AS ${other.alias} ON ${on.join(' AND ')}`, ...other.joins)
    const lambda = args[3]
    const row = evaluate(lambda.body ?? lambda, bind(lambda, scope, [state.row, other.row], state))
    project_(state, { kind: 'lambda', params: ['$row'], body: { kind: 'name', name: '$row' } }, new Map([...scope, ['$row', row]]))
    state.row = row
  }

  /** "from x in db.X join y in db.Y on x.A equals y.B select ..." */
  const querySyntax = (node, outer) => {
    const [first, ...clauses] = node.clauses
    const source = evaluate(first.source, outer)
    if (source.type !== 'query') return value(comment(node))
    const state = clone(source.state)
    const scope = new Map([...outer, [first.name, state.row]])
    scope.state = state
    // "join ... into g" waits for "from y in g.DefaultIfEmpty()" to say how to join.
    const groups = new Map()
    const addJoin = (other, on, left) => state.joins.push(`${left ? 'LEFT JOIN' : 'JOIN'} ${other.table} AS ${other.alias} ON ${on.join(' AND ')}`, ...other.joins)

    for (const clause of clauses) {
      if (clause.kind === 'join') {
        const inner = evaluate(clause.source, scope)
        if (inner.type !== 'query') {
          state.joins.push(`/* join not translated: ${clause.name} */`)
          continue
        }
        const other = inner.state
        const keys = (binding) => (binding.type === 'shape' ? [...binding.members.values()] : [binding]).map(toValue)
        const mine = keys(evaluate(clause.left, scope))
        const innerScope = new Map([...scope, [clause.name, other.row]])
        innerScope.state = other
        const theirs = keys(evaluate(clause.right, innerScope))
        const on = [...mine.map((sql, i) => `${sql} = ${theirs[i]}`), ...other.where]
        if (clause.into) groups.set(clause.into, { other, on })
        else {
          addJoin(other, on, false)
          scope.set(clause.name, other.row)
        }
      } else if (clause.kind === 'from') {
        const emptied = clause.source.kind === 'call' && clause.source.name === 'DefaultIfEmpty'
        const group = groups.get((emptied ? clause.source.object : clause.source).name)
        if (group) {
          addJoin(group.other, group.on, emptied)
          scope.set(clause.name, group.other.row)
          groups.delete((emptied ? clause.source.object : clause.source).name)
          continue
        }
        const inner = evaluate(clause.source, scope)
        if (inner.type !== 'query') {
          state.joins.push(`/* not translated: from ${clause.name} */`)
          continue
        }
        state.joins.push(`JOIN ${inner.state.table} AS ${inner.state.alias} ON ${inner.state.where.length ? condition(inner.state.where) : '1 = 1'}`, ...inner.state.joins)
        scope.set(clause.name, inner.state.row)
      } else if (clause.kind === 'where') state.where.push(toCondition(evaluate(clause.value, scope)))
      else if (clause.kind === 'let') scope.set(clause.name, evaluate(clause.value, scope))
      else if (clause.kind === 'orderby') {
        state.orderBy.push(...clause.keys.map((k) => toValue(evaluate(k.value, scope)) + (k.descending ? ' DESC' : '')))
      } else if (clause.kind === 'group') {
        const key = evaluate(clause.key, scope)
        state.groupBy = (key.type === 'shape' ? [...key.members.values()] : [key]).map(toValue)
        if (clause.into) scope.set(clause.into, { type: 'group', key, element: state.row })
      } else projectResult(state, evaluate(clause.value, scope))
    }
    // A group that was never unfolded still joins its table.
    for (const { other, on } of groups.values()) addJoin(other, on, true)
    return query(state)
  }

  const groupedAggregate = (name, args, group, scope) => {
    if (name === 'Count' || name === 'LongCount') {
      if (!args.length) return value('COUNT(*)')
      const sql = toCondition(apply(args[0], scope.state, scope, group.element))
      return value(`SUM(CASE WHEN ${sql} THEN 1 ELSE 0 END)`)
    }
    if (AGGREGATES[name]) return value(`${AGGREGATES[name]}(${toValue(apply(args[0], scope.state, scope, group.element))})`)
    if (name === 'Select') {
      const column = toValue(apply(args[0], scope.state, scope, group.element))
      return value(column, { grouped: column })
    }
    return null
  }

  const operate = (binding, node, scope) => {
    const state = binding.type === 'collection' ? fromCollection(binding) : clone(binding.state)
    const name = node.name.replace(/Async$/, '')
    const args = node.args.filter((a) => !(a.kind === 'name' && /cancellationToken|^ct$|stoppingToken/i.test(a.name)))
    const [first] = args
    const done = (kind, extra) => {
      state.result = { kind, ...extra }
      return query(state)
    }

    // The rows are already in memory: further LINQ does not reach the database.
    if (state.result?.kind === 'list') return query(state)
    if (IGNORED.has(node.name)) return query(state)
    if (LISTS.has(node.name)) return done('list')
    if (FIRST.test(node.name) || LAST.test(node.name)) {
      if (first) where(state, first, scope)
      if (LAST.test(node.name)) state.orderBy = state.orderBy.map((o) => (o.endsWith(' DESC') ? o.slice(0, -5) : `${o} DESC`))
      return done('first')
    }
    if (name === 'Any' || name === 'All') {
      if (first) where(state, first, scope, name === 'All')
      return done('exists', { negated: name === 'All' })
    }
    if (name === 'Count' || name === 'LongCount') {
      if (first) where(state, first, scope)
      return done('count')
    }
    if (AGGREGATES[name]) return done('aggregate', { func: AGGREGATES[name], sql: first ? toValue(apply(first, state, scope)) : null })

    switch (name) {
      case 'Where':
        where(state, first, scope)
        break
      case 'Select':
        project_(state, first, scope)
        break
      case 'SelectMany': {
        const collection = apply(first, state, scope)
        if (collection.type === 'query') {
          // One row per inner match: a join, with the inner query's own SELECT list.
          const inner = collection.state
          state.joins.push(`JOIN ${inner.table} AS ${inner.alias} ON ${inner.where.length ? condition(inner.where) : '1 = 1'}`, ...inner.joins)
          Object.assign(state, { row: inner.row, items: inner.items, selectAlias: inner.selectAlias })
          break
        }
        if (collection.type !== 'collection') {
          state.joins.push(`/* not translated: ${source(node)} */`)
          break
        }
        const target = model.entities.get(collection.row.entity).navigations.get(collection.navigation).target
        const table = tableOf(target)
        const alias = newAlias(table)
        const columns = model.joinColumns(collection.row.entity, collection.navigation)
        state.joins.push(`JOIN ${table} AS ${alias} ON ${columns?.map((c) => `${alias}.${c.there} = ${collection.row.alias}.${c.here}`).join(' AND ') ?? '1 = 1'}`)
        state.row = entityRow(target, alias)
        state.selectAlias = alias
        break
      }
      case 'Include':
        include(state, first, scope, false)
        break
      case 'ThenInclude':
        include(state, first, scope, true)
        break
      case 'Join':
        joinQuery(state, args, scope, false)
        break
      case 'GroupJoin':
        joinQuery(state, args, scope, true)
        break
      case 'OrderBy':
      case 'OrderByDescending':
      case 'ThenBy':
      case 'ThenByDescending': {
        if (name.startsWith('OrderBy')) state.orderBy = []
        const key = apply(first, state, scope)
        const direction = name.endsWith('Descending') ? ' DESC' : ''
        const keys = key.type === 'shape' ? [...key.members.values()] : [key]
        state.orderBy.push(...keys.map((k) => toValue(k) + direction))
        break
      }
      case 'Order':
      case 'OrderDescending':
        state.orderBy = [`${state.items?.[0]?.sql ?? '1'}${name === 'Order' ? '' : ' DESC'}`]
        break
      case 'Skip':
        state.skip = toValue(evaluate(first, scope))
        break
      case 'Take':
        state.take = toValue(evaluate(first, scope))
        break
      case 'Distinct':
        state.distinct = true
        break
      case 'GroupBy': {
        const key = apply(first, state, scope)
        state.groupBy = (key.type === 'shape' ? [...key.members.values()] : [key]).map(toValue)
        state.row = { type: 'group', key, element: state.row }
        break
      }
      case 'Contains': {
        const needle = toValue(evaluate(first, scope))
        return cond(`${needle} IN ${nested(select(state))}`)
      }
      case 'Find': {
        const entity = model.entities.get(state.entity)
        args.forEach((arg, i) => state.where.push(`${state.alias}.${entity?.columns.get(entity.key[i]) ?? 'id'} = ${toValue(evaluate(arg, scope))}`))
        return done('first')
      }
      default:
        state.joins.push(`/* not translated: .${node.name}(${args.map(source).join(', ')}) */`)
    }
    return query(state)
  }

  const call = (node, scope) => {
    const { object, name, args } = node
    const arg = (i) => evaluate(args[i], scope)
    if (!object) return value(comment(node))

    const owner = object.kind === 'name' ? object.name : null
    if (owner === 'string' && /^IsNullOr(Empty|WhiteSpace)$/.test(name)) {
      const sql = toValue(arg(0))
      return cond(`(${sql} IS NULL OR ${sql} = N'')`)
    }
    if (owner === 'DateTime' && name === 'SpecifyKind') return arg(0)
    if (owner === 'Convert') return arg(0)
    if (name === 'Set' && node.typeArgs.length && owner && model.isContext(context.typeOf(owner))) {
      return query(newState(context.typeArgument(node.typeArgs[0])))
    }

    const target = evaluate(object, scope)
    if (target.grouped) {
      if (name === 'Distinct') return value(`DISTINCT ${target.grouped}`, { grouped: target.grouped, distinct: true })
      if (name === 'Count') return value(`COUNT(${target.sql})`)
      if (AGGREGATES[name]) return value(`${AGGREGATES[name]}(${target.sql})`)
    }
    if (target.type === 'query' || target.type === 'collection') return operate(target, node, scope)
    if (target.type === 'group') return groupedAggregate(name, args, target, scope) ?? value(comment(node))
    if (name === 'Contains' && args.length === 1) {
      const needle = toValue(arg(0))
      if (target.list) return cond(`${needle} IN ${target.sql}`)
      if (target.captured) return cond(`${needle} IN (${target.sql})`)
      return cond(`${toValue(target)} LIKE N'%' + ${needle} + N'%'`)
    }
    if (name === 'StartsWith') return cond(`${toValue(target)} LIKE ${toValue(arg(0))} + N'%'`)
    if (name === 'EndsWith') return cond(`${toValue(target)} LIKE N'%' + ${toValue(arg(0))}`)
    if (name === 'Equals') return cond(`${toValue(target)} = ${toValue(arg(0))}`)
    if (name === 'ToLower' || name === 'ToLowerInvariant') return value(`LOWER(${toValue(target)})`)
    if (name === 'ToUpper' || name === 'ToUpperInvariant') return value(`UPPER(${toValue(target)})`)
    if (name === 'Trim') return value(`LTRIM(RTRIM(${toValue(target)}))`)
    if (name === 'ToString' || name === 'GetValueOrDefault') return target
    return value(comment(node))
  }

  return {
    evaluate: (node, scope = new Map()) => evaluate(node, scope),
    toValue,
    toCondition,
    newState,
    query,
    select,
    touched,
  }
}
