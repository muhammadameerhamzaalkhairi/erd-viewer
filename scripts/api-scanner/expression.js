// Parses one C# expression into a small tree, enough for LINQ chains and lambdas.
// Anything it does not understand becomes a "raw" node that keeps the source text.
import { closing, compact, is, isId, skipGeneric, splitArgs } from './cursor.js'

const BINARY = [['??'], ['||'], ['&&'], ['|'], ['^'], ['&'], ['==', '!='], ['<', '>', '<=', '>='], ['+', '-'], ['*', '/', '%']]
const ASSIGN = ['=', '+=', '-=', '*=', '/=', '??=', '|=', '&=']
const PREDEFINED = new Set(['bool', 'byte', 'char', 'decimal', 'double', 'float', 'int', 'long', 'short', 'string', 'uint', 'ulong'])

export function parser(file) {
  const { tokens } = file

  const node = (kind, from, to, rest) => ({ kind, from, to, ...rest })

  const lambdaStart = (i, to) => {
    if (isId(tokens[i], 'async') || isId(tokens[i], 'static')) i++
    if (isId(tokens[i]) && is(tokens[i + 1], '=>')) return { params: [tokens[i].value], body: i + 2 }
    if (is(tokens[i], '(') && is(tokens[closing(file, i) + 1], '=>') && closing(file, i) < to) {
      const params = splitArgs(file, i + 1, closing(file, i)).map(([, end]) => tokens[end - 1].value)
      return { params, body: closing(file, i) + 2 }
    }
    return null
  }

  /** A whole argument or initializer value in [from, to). */
  const expression = (from, to) => {
    if (to <= from) return node('raw', from, to)
    if (isQueryStart(from)) return queryExpression(from, to)
    const lambda = lambdaStart(from, to)
    if (lambda) {
      const block = is(tokens[lambda.body], '{')
      const body = block ? node('block', lambda.body, to) : expression(lambda.body, to)
      return node('lambda', from, to, { params: lambda.params, body })
    }
    const parsed = assignment(from, to)
    return parsed.to === to ? parsed : node('raw', from, to)
  }

  // ---------- "from x in ... select ..." ----------

  const isQueryStart = (i) => isId(tokens[i], 'from') && (isId(tokens[i + 2], 'in') || isId(tokens[i + 3], 'in'))

  /** Positions of `words` outside any brackets. */
  const find = (from, to, words) => {
    const at = []
    for (let i = from; i < to; i++) {
      if (is(tokens[i], '(') || is(tokens[i], '[') || is(tokens[i], '{')) i = closing(file, i)
      else if (tokens[i].type === 'id' && words.includes(tokens[i].value) && !is(tokens[i - 1], '.')) at.push(i)
    }
    return at
  }

  const queryExpression = (from, to) => {
    const starts = find(from, to, ['from', 'join', 'where', 'let', 'orderby', 'select', 'group'])
    const clauses = starts.map((start, n) => {
      const end = starts[n + 1] ?? to
      const kind = tokens[start].value
      const [at] = find(start + 1, end, ['in'])
      if (kind === 'from') return { kind, name: tokens[at - 1].value, source: expression(at + 1, end) }
      if (kind === 'join') {
        const [on] = find(at, end, ['on'])
        const [equals] = find(on, end, ['equals'])
        const [into] = find(equals, end, ['into'])
        return {
          kind,
          name: tokens[at - 1].value,
          source: expression(at + 1, on),
          left: expression(on + 1, equals),
          right: expression(equals + 1, into ?? end),
          into: into ? tokens[into + 1].value : null,
        }
      }
      if (kind === 'let') return { kind, name: tokens[start + 1].value, value: expression(start + 3, end) }
      if (kind === 'orderby') {
        const keys = splitArgs(file, start + 1, end).map(([a, b]) => {
          const word = tokens[b - 1].value
          const ordered = word === 'ascending' || word === 'descending'
          return { value: expression(a, ordered ? b - 1 : b), descending: word === 'descending' }
        })
        return { kind, keys }
      }
      if (kind === 'group') {
        const [by] = find(start, end, ['by'])
        const [into] = find(by, end, ['into'])
        return { kind, key: expression(by + 1, into ?? end), into: into ? tokens[into + 1].value : null }
      }
      return { kind, value: expression(start + 1, end) }
    })
    return node('query', from, to, { clauses })
  }

  const assignment = (from, to) => {
    const left = ternary(from, to)
    const op = tokens[left.to]
    if (left.to < to && op.type === 'punct' && ASSIGN.includes(op.value)) {
      const value = expression(left.to + 1, to)
      return node('assign', from, value.to, { op: op.value, target: left, value })
    }
    return left
  }

  const ternary = (from, to) => {
    const test = binary(0, from, to)
    if (!(test.to < to && is(tokens[test.to], '?'))) return test
    const yes = ternary(test.to + 1, to)
    if (!is(tokens[yes.to], ':')) return test
    const no = ternary(yes.to + 1, to)
    return node('ternary', from, no.to, { test, yes, no })
  }

  const binary = (level, from, to) => {
    if (level === BINARY.length) return unary(from, to)
    let left = binary(level + 1, from, to)
    while (left.to < to) {
      const token = tokens[left.to]
      // "x is null", "x is not null", "x is A or B" and "x as T".
      if (level === 7 && (isId(token, 'is') || isId(token, 'as'))) {
        let end = left.to + 1
        const negated = isId(tokens[end], 'not')
        if (negated) end++
        const values = [unary(end, to)]
        while (values.at(-1).to < to && isId(tokens[values.at(-1).to], 'or')) values.push(unary(values.at(-1).to + 1, to))
        left = token.value === 'as' ? node(left.kind, from, values[0].to, left) : node('is', from, values.at(-1).to, { object: left, values, negated })
        left.from = from
        left.to = values.at(-1).to
        continue
      }
      // ">>" arrives as two ">" tokens; type arguments were consumed earlier.
      if (!(token.type === 'punct' && BINARY[level].includes(token.value))) break
      const right = binary(level + 1, left.to + 1, to)
      left = node('binary', from, right.to, { op: token.value, left, right })
    }
    return left
  }

  const isTypeText = (from, to) => {
    for (let i = from; i < to; i++) {
      if (!(tokens[i].type === 'id' || ['.', '<', '>', '?', '[', ']', ',', '::'].includes(tokens[i].value))) return false
    }
    return to > from
  }

  const unary = (from, to) => {
    const token = tokens[from]
    if (from >= to) return node('raw', from, from)
    if (is(token, '!') || is(token, '-') || is(token, '++') || is(token, '--')) {
      const value = unary(from + 1, to)
      return node('unary', from, value.to, { op: token.value, value })
    }
    if (isId(token, 'await') || isId(token, 'throw')) {
      const value = unary(from + 1, to)
      return { ...value, from }
    }
    // A cast: "(int?)v.Id".
    if (is(token, '(')) {
      const end = closing(file, from)
      const next = tokens[end + 1]
      if (end + 1 < to && isTypeText(from + 1, end) && (next.type !== 'punct' || next.value === '(')) {
        const value = unary(end + 1, to)
        return { ...value, from }
      }
    }
    return postfix(from, to)
  }

  const argumentsOf = (open) => splitArgs(file, open + 1, closing(file, open)).map(([a, b]) => {
    // Named arguments and ref/out keep only the value.
    if (isId(tokens[a]) && is(tokens[a + 1], ':')) a += 2
    if (isId(tokens[a], 'ref') || isId(tokens[a], 'out')) a += 1
    return expression(a, b)
  })

  const initializer = (open) => splitArgs(file, open + 1, closing(file, open)).map(([a, b]) => {
    if (isId(tokens[a]) && is(tokens[a + 1], '=')) return { name: tokens[a].value, value: expression(a + 2, b) }
    const value = expression(a, b)
    return { name: value.kind === 'member' || value.kind === 'name' ? value.name : null, value }
  })

  const creation = (from, to) => {
    let i = from + 1
    const typeFrom = i
    while (i < to && !is(tokens[i], '(') && !is(tokens[i], '{')) {
      if (is(tokens[i], '<')) i = skipGeneric(file, i) ?? i + 1
      else if (is(tokens[i], '[')) i = closing(file, i) + 1
      else if (tokens[i].type === 'id' || is(tokens[i], '.') || is(tokens[i], '?')) i++
      else break
    }
    const type = compact(file, typeFrom, i)
    let args = []
    let members = null
    if (is(tokens[i], '(')) {
      args = argumentsOf(i)
      i = closing(file, i) + 1
    }
    if (is(tokens[i], '{') && i < to) {
      members = initializer(i)
      i = closing(file, i) + 1
    }
    return node('new', from, i, { type, args, members })
  }

  const primary = (from, to) => {
    const token = tokens[from]
    if (!token) return node('raw', from, from)
    if (token.type === 'str') return node('literal', from, from + 1, { value: token.value, type: 'string', holes: token.holes })
    if (token.type === 'num') return node('literal', from, from + 1, { value: token.value.replace(/[_mMdDfFlLuU]+$/, ''), type: 'number' })
    if (token.type === 'char') return node('literal', from, from + 1, { value: token.value, type: 'string' })
    if (is(token, '(')) {
      const end = closing(file, from)
      return node('paren', from, end + 1, { value: expression(from + 1, end) })
    }
    if (isId(token, 'new')) return creation(from, to)
    if (token.type !== 'id') return node('raw', from, from + 1)
    if (['true', 'false', 'null'].includes(token.value)) return node('literal', from, from + 1, { value: token.value, type: token.value === 'null' ? 'null' : 'bool' })
    const generic = skipGeneric(file, from + 1)
    if (generic && is(tokens[generic], '(')) {
      const typeArgs = splitArgs(file, from + 2, generic - 1).map(([a, b]) => compact(file, a, b))
      return node('call', from, closing(file, generic) + 1, { object: null, name: token.value, typeArgs, args: argumentsOf(generic) })
    }
    if (is(tokens[from + 1], '(')) return node('call', from, closing(file, from + 1) + 1, { object: null, name: token.value, typeArgs: [], args: argumentsOf(from + 1) })
    // "string.IsNullOrEmpty" and similar keep the keyword as a name.
    return node('name', from, from + 1, { name: token.value, predefined: PREDEFINED.has(token.value) })
  }

  const postfix = (from, to) => {
    let value = primary(from, to)
    while (value.to < to) {
      const i = value.to
      const token = tokens[i]
      if ((is(token, '.') || is(token, '?.')) && isId(tokens[i + 1])) {
        const name = tokens[i + 1].value
        const generic = skipGeneric(file, i + 2)
        const open = generic ?? i + 2
        if (is(tokens[open], '(')) {
          const typeArgs = generic ? splitArgs(file, i + 3, generic - 1).map(([a, b]) => compact(file, a, b)) : []
          value = node('call', from, closing(file, open) + 1, { object: value, name, typeArgs, args: argumentsOf(open) })
        } else value = node('member', from, i + 2, { object: value, name })
      } else if (is(token, '!') || is(token, '++') || is(token, '--')) {
        value = { ...value, to: i + 1 }
      } else if (is(token, '[')) {
        value = node('index', from, closing(file, i) + 1, { object: value })
      } else if (is(token, '?') && is(tokens[i + 1], '[')) {
        value = node('index', from, closing(file, i + 1) + 1, { object: value })
      } else break
    }
    return value
  }

  return { expression, postfix, assignment }
}
