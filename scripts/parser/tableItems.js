// Parses one column or table constraint, as found inside CREATE TABLE (...) or
// after ALTER TABLE ... ADD. It consumes only what it recognises and returns where
// it stopped, because T-SQL does not require a semicolon between statements.
import { closingParen, isName, isPunct, isWord, readName, sourceText, splitByComma, wordsAt } from './cursor.js'

const CONSTRAINT_STARTS = ['CONSTRAINT', 'PRIMARY', 'UNIQUE', 'FOREIGN', 'CHECK', 'DEFAULT', 'KEY', 'INDEX', 'FULLTEXT', 'SPATIAL', 'EXCLUDE']

export const startsConstraint = (token) => isWord(token, ...CONSTRAINT_STARTS)

/** "(a, b DESC)" -> ["a", "b"] */
function readColumnList(tokens, i) {
  if (!isPunct(tokens[i], '(')) return { columns: [], end: i }
  const close = closingParen(tokens, i)
  const columns = splitByComma(tokens, i + 1, close).map((part) => part[0].value)
  return { columns, end: close + 1 }
}

function skipIndexOptions(tokens, i) {
  for (;;) {
    if (isWord(tokens[i], 'CLUSTERED', 'NONCLUSTERED', 'HASH', 'BTREE', 'USING')) i++
    else if (isWord(tokens[i], 'WITH') && isPunct(tokens[i + 1], '(')) i = closingParen(tokens, i + 1) + 1
    else if (isWord(tokens[i], 'ON') && isName(tokens[i + 1]) && !isWord(tokens[i + 1], 'DELETE', 'UPDATE')) i += 2
    else return i
  }
}

/** REFERENCES table [(cols)] [ON DELETE x] [ON UPDATE y] */
function readReference(tokens, i) {
  const target = readName(tokens, i + 1)
  const { columns, end } = readColumnList(tokens, target.end)
  const reference = { target, targetColumns: columns, onDelete: 'NO ACTION', onUpdate: 'NO ACTION' }
  let j = end
  for (;;) {
    if (isWord(tokens[j], 'ON') && isWord(tokens[j + 1], 'DELETE', 'UPDATE')) {
      const key = tokens[j + 1].upper === 'DELETE' ? 'onDelete' : 'onUpdate'
      j += 2
      const words = [tokens[j].upper]
      if (isWord(tokens[j], 'SET', 'NO')) words.push(tokens[++j].upper)
      j++
      reference[key] = words.join(' ')
    } else if (wordsAt(tokens, j, 'NOT', 'FOR', 'REPLICATION')) j += 3
    else if (wordsAt(tokens, j, 'NOT', 'DEFERRABLE')) j += 2
    else if (isWord(tokens[j], 'DEFERRABLE')) j++
    else if (isWord(tokens[j], 'INITIALLY', 'MATCH')) j += 2
    else return { reference, end: j }
  }
}

/** Table-level constraint. Returns { constraint, end }. */
export function readConstraint(sql, tokens, i) {
  let name = null
  if (isWord(tokens[i], 'CONSTRAINT')) {
    i++
    if (!isWord(tokens[i], 'PRIMARY', 'UNIQUE', 'FOREIGN', 'CHECK', 'DEFAULT')) name = tokens[i++].value
  }
  const head = tokens[i]

  if (isWord(head, 'PRIMARY') || isWord(head, 'UNIQUE')) {
    const kind = head.upper === 'PRIMARY' ? 'primaryKey' : 'unique'
    i += isWord(tokens[i + 1], 'KEY', 'INDEX') ? 2 : 1
    i = skipIndexOptions(tokens, i)
    if (isName(tokens[i]) && isPunct(tokens[i + 1], '(')) name ??= tokens[i++].value
    const { columns, end } = readColumnList(tokens, i)
    return { constraint: { kind, name, columns }, end: skipIndexOptions(tokens, end) }
  }
  if (isWord(head, 'FOREIGN')) {
    i += 2
    if (isName(tokens[i])) name ??= tokens[i++].value
    const { columns, end } = readColumnList(tokens, i)
    const { reference, end: after } = readReference(tokens, end)
    return { constraint: { kind: 'foreignKey', name, columns, ...reference }, end: after }
  }
  if (isWord(head, 'CHECK')) {
    let j = i + 1
    if (wordsAt(tokens, j, 'NOT', 'FOR', 'REPLICATION')) j += 3
    return { constraint: { kind: 'check', name }, end: closingParen(tokens, j) + 1 }
  }
  if (isWord(head, 'DEFAULT')) {
    // T-SQL: ADD CONSTRAINT x DEFAULT (expr) FOR column
    const { text, end } = readExpression(sql, tokens, i + 1)
    const column = isWord(tokens[end], 'FOR') ? tokens[end + 1].value : null
    return { constraint: { kind: 'default', name, value: text, column }, end: column ? end + 2 : end }
  }
  // MySQL secondary indexes do not affect the diagram.
  while (i < tokens.length && !isPunct(tokens[i], '(')) i++
  return { constraint: { kind: 'index', name }, end: closingParen(tokens, i) + 1 }
}

/** A DEFAULT value: literal, function call, parenthesised expression or cast. */
function readExpression(sql, tokens, i) {
  const start = i
  if (isPunct(tokens[i], '-') || isPunct(tokens[i], '+')) i++
  if (isPunct(tokens[i], '(')) i = closingParen(tokens, i) + 1
  else {
    i++
    while (isPunct(tokens[i], '.')) i += 2
    if (isPunct(tokens[i], '(')) i = closingParen(tokens, i) + 1
  }
  while (isPunct(tokens[i], '::')) {
    i += 2
    while (isWord(tokens[i], 'VARYING', 'PRECISION')) i++
    if (isPunct(tokens[i], '(')) i = closingParen(tokens, i) + 1
  }
  return { text: sourceText(sql, tokens.slice(start, i)), end: i }
}

function readType(sql, tokens, i) {
  const start = i
  const name = readName(tokens, i)
  if (!name) return { text: '', end: i }
  i = name.end
  while (isWord(tokens[i], 'VARYING', 'PRECISION', 'UNSIGNED', 'SIGNED', 'ZEROFILL')) i++
  if (isPunct(tokens[i], '(')) i = closingParen(tokens, i) + 1
  while (isWord(tokens[i], 'UNSIGNED', 'ZEROFILL')) i++
  if (isWord(tokens[i], 'WITH', 'WITHOUT') && wordsAt(tokens, i + 1, 'TIME', 'ZONE')) i += 3
  while (isPunct(tokens[i], '[')) i += isPunct(tokens[i + 1], ']') ? 2 : 3
  // Brackets and quotes are dropped so "[nvarchar](40)" reads as "nvarchar(40)".
  const text = sourceText(sql, tokens.slice(start, i)).replace(/[[\]`"](?=\w)|(?<=\w)[\]`"]/g, '')
  return { text, end: i }
}

/** Column definition. Returns { column, constraints, end }. */
export function readColumn(sql, tokens, i) {
  const column = { name: tokens[i].value, type: '', nullable: true, default: null, identity: false, computed: null }
  const constraints = []
  i++

  if (isWord(tokens[i], 'AS')) {
    const { text, end } = readExpression(sql, tokens, i + 1)
    column.computed = text
    i = isWord(tokens[end], 'PERSISTED') ? end + 1 : end
  } else {
    const type = readType(sql, tokens, i)
    column.type = type.text
    column.identity = /^(small|big)?serial$/i.test(type.text)
    i = type.end
  }

  let constraintName = null
  for (;;) {
    const token = tokens[i]
    if (wordsAt(tokens, i, 'NOT', 'NULL')) { column.nullable = false; i += 2 }
    else if (isWord(token, 'NULL')) { column.nullable = true; i++ }
    else if (isWord(token, 'IDENTITY', 'AUTO_INCREMENT', 'AUTOINCREMENT')) {
      column.identity = true
      i = isPunct(tokens[i + 1], '(') ? closingParen(tokens, i + 1) + 1 : i + 1
    } else if (isWord(token, 'GENERATED')) {
      while (!isWord(tokens[i], 'AS')) i++
      i++
      if (isWord(tokens[i], 'IDENTITY')) { column.identity = true; i++ }
      if (isPunct(tokens[i], '(')) i = closingParen(tokens, i) + 1
      if (isWord(tokens[i], 'STORED', 'VIRTUAL')) i++
    } else if (isWord(token, 'CONSTRAINT')) { constraintName = tokens[i + 1].value; i += 2 }
    else if (isWord(token, 'DEFAULT')) {
      const { text, end } = readExpression(sql, tokens, i + 1)
      column.default = text
      constraints.push({ kind: 'default', name: constraintName, column: column.name, value: text })
      constraintName = null
      i = end
    } else if (isWord(token, 'PRIMARY') || isWord(token, 'UNIQUE')) {
      const kind = token.upper === 'PRIMARY' ? 'primaryKey' : 'unique'
      i += isWord(tokens[i + 1], 'KEY') ? 2 : 1
      i = skipIndexOptions(tokens, i)
      constraints.push({ kind, name: constraintName, columns: [column.name] })
      constraintName = null
    } else if (isWord(token, 'REFERENCES') || wordsAt(tokens, i, 'FOREIGN', 'KEY', 'REFERENCES')) {
      if (isWord(token, 'FOREIGN')) i += 2
      const { reference, end } = readReference(tokens, i)
      constraints.push({ kind: 'foreignKey', name: constraintName, columns: [column.name], ...reference })
      constraintName = null
      i = end
    } else if (isWord(token, 'CHECK')) {
      let j = i + 1
      if (wordsAt(tokens, j, 'NOT', 'FOR', 'REPLICATION')) j += 3
      constraints.push({ kind: 'check', name: constraintName })
      constraintName = null
      i = closingParen(tokens, j) + 1
    } else if (isWord(token, 'COLLATE', 'COMMENT')) i += 2
    else if (wordsAt(tokens, i, 'CHARACTER', 'SET')) i += 3
    else if (isWord(token, 'ON') && isWord(tokens[i + 1], 'UPDATE')) i = readExpression(sql, tokens, i + 2).end
    else if (isWord(token, 'ROWGUIDCOL', 'SPARSE', 'UNSIGNED', 'ZEROFILL', 'INVISIBLE', 'VISIBLE')) i++
    else break
  }
  return { column, constraints, end: i }
}
