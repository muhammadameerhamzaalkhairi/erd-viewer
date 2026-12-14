// Turns a translated query (see linq.js) into readable T-SQL.

export const condition = (parts, joiner = 'AND') => {
  if (parts.length === 1) return parts[0]
  // An OR inside an AND needs brackets, and the other way round.
  const other = joiner === 'AND' ? ' OR ' : ' AND '
  return parts.map((p) => (topLevel(p, other) ? `(${p})` : p)).join(` ${joiner} `)
}

/** Is `word` used outside any brackets? */
function topLevel(sql, word) {
  let depth = 0
  for (let i = 0; i < sql.length; i++) {
    if (sql[i] === '(') depth++
    else if (sql[i] === ')') depth--
    else if (depth === 0 && sql.startsWith(word, i)) return true
  }
  return false
}

const indent = (sql, by = '  ') => sql.split('\n').map((line) => by + line).join('\n')

export const nested = (sql) => `(\n${indent(sql)}\n)`

function columns(state) {
  if (state.items) return state.items.map((item) => (item.name ? `${item.sql} AS ${item.name}` : item.sql))
  return [state.selectAlias, ...state.included].map((alias) => `${alias}.*`)
}

/** FROM, JOIN, WHERE, GROUP BY and HAVING. */
function tail(state) {
  const lines = [`FROM ${state.table} AS ${state.alias}`, ...state.joins]
  if (state.where.length) lines.push(`WHERE ${condition(state.where)}`)
  if (state.groupBy.length) lines.push(`GROUP BY ${state.groupBy.join(', ')}`)
  if (state.having.length) lines.push(`HAVING ${condition(state.having)}`)
  return lines
}

export function select(state) {
  const { result } = state
  if (result?.kind === 'exists') {
    return `SELECT CASE WHEN ${exists(state)} THEN 1 ELSE 0 END`
  }
  if (result?.kind === 'count') return ['SELECT COUNT(*)', ...tail(state)].join('\n')
  if (result?.kind === 'aggregate') return [`SELECT ${result.func}(${result.sql ?? state.items?.[0]?.sql ?? '*'})`, ...tail(state)].join('\n')

  const paged = state.skip !== null
  const top = !paged && (result?.kind === 'first' ? 1 : state.take)
  const head = `SELECT${state.distinct ? ' DISTINCT' : ''}${top ? ` TOP ${top}` : ''}`
  const list = columns(state)
  const lines = list.join(', ').length <= 72 ? [`${head} ${list.join(', ')}`] : [head, indent(list.join(',\n'))]
  lines.push(...tail(state))
  const order = state.orderBy.length ? state.orderBy.join(', ') : paged ? '(SELECT NULL)' : null
  if (order) lines.push(`ORDER BY ${order}`)
  if (paged) {
    const take = result?.kind === 'first' ? 1 : state.take
    lines.push(`OFFSET ${state.skip} ROWS${take ? ` FETCH NEXT ${take} ROWS ONLY` : ''}`)
  }
  return lines.join('\n')
}

/** "EXISTS (...)" for Any(); All() becomes NOT EXISTS of the failing rows. */
export function exists(state) {
  const inner = ['SELECT 1', ...tail(state)].join('\n')
  return `${state.result?.negated ? 'NOT EXISTS' : 'EXISTS'} ${nested(inner)}`
}
