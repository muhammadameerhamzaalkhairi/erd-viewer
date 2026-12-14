// Holds the tables as statements are applied in file order, the same way the
// database itself would build them.
import { closingParen, isName, isPunct, isWord, readName, splitByComma, wordsAt } from './cursor.js'
import { readColumn, readConstraint, startsConstraint } from './tableItems.js'

const lower = (value) => value.toLowerCase()
const sameColumns = (a, b) => a.length === b.length && a.every((column) => b.some((other) => lower(other) === lower(column)))

export class Schema {
  constructor(defaultSchema, warn) {
    this.defaultSchema = defaultSchema
    this.warn = warn
    this.tables = new Map()
  }

  key(name) {
    return lower(`${name.schema ?? this.defaultSchema}.${name.name}`)
  }

  id(name) {
    const schema = name.schema ?? this.defaultSchema
    return schema ? `${schema}.${name.name}` : name.name
  }

  find(name) {
    return this.tables.get(this.key(name)) ?? null
  }

  findColumn(table, columnName) {
    return table.columns.find((column) => lower(column.name) === lower(columnName)) ?? null
  }

  createTable(sql, tokens, i) {
    let j = i + 2
    if (wordsAt(tokens, j, 'IF', 'NOT', 'EXISTS')) j += 3
    if (tokens[j]?.type === 'temp' || tokens[j]?.type === 'var') return j + 1
    const name = readName(tokens, j)
    if (!name || !isPunct(tokens[name.end], '(')) {
      this.warn('unparsed-table', `CREATE TABLE without a column list was not parsed`, tokens[i].line, name?.name)
      return j + 1
    }
    const close = closingParen(tokens, name.end)
    if (this.find(name)) {
      this.warn('duplicate-table', `Table is created more than once; the first definition is kept`, tokens[i].line, this.id(name))
      return close + 1
    }
    const table = {
      id: this.id(name), name: name.name, schema: name.schema ?? (this.defaultSchema || null),
      columns: [], primaryKey: null, uniques: [], foreignKeys: [], checks: [], line: tokens[i].line,
    }
    this.tables.set(this.key(name), table)
    for (const item of splitByComma(tokens, name.end + 1, close)) this.addItem(sql, table, item, 0)
    return close + 1
  }

  /** Adds one column or constraint and returns the index after it. */
  addItem(sql, table, tokens, i) {
    const line = tokens[i].line
    const inList = i === 0
    let end
    if (startsConstraint(tokens[i])) {
      const result = readConstraint(sql, tokens, i)
      this.addConstraint(table, result.constraint, line)
      end = result.end
    } else {
      const { column, constraints, end: after } = readColumn(sql, tokens, i)
      if (this.findColumn(table, column.name)) {
        this.warn('duplicate-column', `Column ${column.name} is added twice`, line, table.id)
      } else {
        table.columns.push(column)
        for (const constraint of constraints) this.addConstraint(table, constraint, line)
      }
      end = after
    }
    // Inside CREATE TABLE every token of an item should be understood.
    if (inList && end < tokens.length) {
      this.warn('unparsed-clause', `Ignored "${tokens.slice(end).map((t) => t.value).join(' ')}"`, line, table.id)
    }
    return end
  }

  addConstraint(table, constraint, line) {
    const { kind, name } = constraint
    if (kind === 'primaryKey') {
      if (table.primaryKey) return this.warn('duplicate-primary-key', 'A second primary key was ignored', line, table.id)
      table.primaryKey = { name, columns: constraint.columns }
      for (const columnName of constraint.columns) {
        const column = this.findColumn(table, columnName)
        if (column) column.nullable = false
      }
    } else if (kind === 'unique') table.uniques.push({ name, columns: constraint.columns })
    else if (kind === 'foreignKey') table.foreignKeys.push({ ...constraint, line })
    else if (kind === 'check') table.checks.push(name)
    else if (kind === 'default' && constraint.column) {
      const column = this.findColumn(table, constraint.column)
      if (column) column.default = constraint.value
      table.checks.push(name)
    }
  }

  dropConstraint(table, name, line) {
    const matches = (item) => item?.name && lower(item.name) === lower(name)
    let found = false
    const remove = (list, matcher) => list.filter((item) => (matcher(item) ? !(found = true) : true))
    table.foreignKeys = remove(table.foreignKeys, matches)
    table.uniques = remove(table.uniques, matches)
    table.checks = remove(table.checks, (check) => check && lower(check) === lower(name))
    if (matches(table.primaryKey)) { table.primaryKey = null; found = true }
    if (found) this.warn('constraint-dropped', `Constraint ${name} is dropped later in the script`, line, table.id, 'info')
    else this.warn('unknown-constraint', `DROP CONSTRAINT ${name}: no such constraint`, line, table.id)
  }

  alterTable(sql, tokens, i) {
    let j = i + 2
    if (wordsAt(tokens, j, 'IF', 'EXISTS')) j += 2
    if (isWord(tokens[j], 'ONLY')) j++
    const name = readName(tokens, j)
    if (!name) return j
    j = name.end
    if (wordsAt(tokens, j, 'WITH', 'CHECK') || wordsAt(tokens, j, 'WITH', 'NOCHECK')) j += 2
    const table = this.find(name)
    const line = tokens[i].line
    if (!table) {
      this.warn('unknown-table', `ALTER TABLE on a table that was not created in this file`, line, this.id(name))
      return j
    }

    // MySQL and PostgreSQL allow "ADD x, ADD y" in one statement.
    for (;;) {
      if (isWord(tokens[j], 'ADD')) {
        j++
        for (;;) {
          if (isWord(tokens[j], 'COLUMN')) j++
          if (wordsAt(tokens, j, 'IF', 'NOT', 'EXISTS')) j += 3
          j = this.addItem(sql, table, tokens, j)
          if (!isPunct(tokens[j], ',') || isWord(tokens[j + 1], 'ADD', 'DROP', 'ALTER', 'MODIFY')) break
          j++
        }
      } else if (isWord(tokens[j], 'DROP')) j = this.alterDrop(table, tokens, j + 1)
      else if (isWord(tokens[j], 'ALTER', 'MODIFY', 'CHANGE')) j = this.alterColumn(sql, table, tokens, j)
      else if (isWord(tokens[j], 'CHECK', 'NOCHECK', 'ENABLE', 'DISABLE', 'SET', 'OWNER')) return j + 1
      else {
        this.warn('unparsed-alter', `ALTER TABLE action "${tokens[j]?.value ?? ''}" is not supported`, line, table.id)
        return j
      }
      if (!isPunct(tokens[j], ',')) return j
      j++
    }
  }

  alterDrop(table, tokens, j) {
    const line = tokens[j]?.line
    if (wordsAt(tokens, j, 'FOREIGN', 'KEY') || isWord(tokens[j], 'CONSTRAINT', 'INDEX', 'CHECK')) {
      j += isWord(tokens[j], 'FOREIGN') ? 2 : 1
      if (wordsAt(tokens, j, 'IF', 'EXISTS')) j += 2
      this.dropConstraint(table, tokens[j].value, line)
      return j + 1
    }
    if (wordsAt(tokens, j, 'PRIMARY', 'KEY')) { table.primaryKey = null; return j + 2 }
    if (isWord(tokens[j], 'COLUMN')) j++
    if (wordsAt(tokens, j, 'IF', 'EXISTS')) j += 2
    table.columns = table.columns.filter((column) => lower(column.name) !== lower(tokens[j].value))
    return j + 1
  }

  alterColumn(sql, table, tokens, j) {
    const verb = tokens[j].upper
    j++
    if (isWord(tokens[j], 'COLUMN')) j++
    const column = this.findColumn(table, tokens[j]?.value ?? '')
    if (!column) {
      this.warn('unknown-column', `${verb} of unknown column ${tokens[j]?.value}`, tokens[j]?.line, table.id)
      return j + 1
    }
    // PostgreSQL: ALTER COLUMN x SET/DROP ..., or TYPE t
    if (isWord(tokens[j + 1], 'SET', 'DROP')) {
      const set = tokens[j + 1].upper === 'SET'
      if (wordsAt(tokens, j + 2, 'NOT', 'NULL')) { column.nullable = !set; return j + 4 }
      if (isWord(tokens[j + 2], 'DEFAULT')) {
        column.default = set ? tokens[j + 3].value : null
        return set ? j + 4 : j + 3
      }
      return j + 2
    }
    if (verb === 'CHANGE') j++
    if (isWord(tokens[j + 1], 'TYPE')) j++
    const result = readColumn(sql, tokens, j)
    Object.assign(column, {
      type: result.column.type,
      nullable: result.column.nullable,
      identity: column.identity || result.column.identity,
      default: result.column.default ?? column.default,
    })
    return result.end
  }

  createIndex(tokens, i) {
    let j = i + 1
    let unique = false
    while (isWord(tokens[j], 'UNIQUE', 'CLUSTERED', 'NONCLUSTERED')) unique = tokens[j++].upper === 'UNIQUE' || unique
    if (!isWord(tokens[j], 'INDEX')) return i + 1
    while (j < tokens.length && !isWord(tokens[j], 'ON')) j++
    const name = readName(tokens, j + 1)
    if (!name) return j
    let k = name.end
    while (k < tokens.length && !isPunct(tokens[k], '(')) k++
    const close = closingParen(tokens, k)
    if (!unique) return close + 1
    const columns = splitByComma(tokens, k + 1, close).map((part) => part[0].value)
    let m = close + 1
    if (isWord(tokens[m], 'INCLUDE') && isPunct(tokens[m + 1], '(')) m = closingParen(tokens, m + 1) + 1
    const table = this.find(name)
    // A filtered index only limits some rows, so it must not imply a 1:1 relationship.
    if (table && !isWord(tokens[m], 'WHERE')) table.uniques.push({ name: null, columns })
    return m
  }

  dropTable(tokens, i) {
    let j = i + 2
    if (wordsAt(tokens, j, 'IF', 'EXISTS')) j += 2
    while (isName(tokens[j])) {
      const name = readName(tokens, j)
      this.tables.delete(this.key(name))
      j = name.end
      if (!isPunct(tokens[j], ',')) break
      j++
    }
    return j
  }

  /** Resolves FK targets after all statements have been applied. */
  relationships() {
    const result = []
    for (const table of this.tables.values()) {
      for (const fk of table.foreignKeys) {
        const target = this.find(fk.target)
        if (!target) {
          this.warn('unresolved-foreign-key', `Foreign key points to missing table ${this.id(fk.target)}`, fk.line, table.id)
          continue
        }
        const targetColumns = fk.targetColumns.length ? fk.targetColumns : (target.primaryKey?.columns ?? [])
        const missing = [
          ...fk.columns.filter((c) => !this.findColumn(table, c)),
          ...targetColumns.filter((c) => !this.findColumn(target, c)),
        ]
        if (missing.length || targetColumns.length !== fk.columns.length) {
          this.warn('unresolved-foreign-key', `Foreign key columns do not match (${fk.columns.join(', ')})`, fk.line, table.id)
        }
        const keys = [table.primaryKey, ...table.uniques].filter(Boolean)
        const isUnique = keys.some((key) => key.columns.every((c) => fk.columns.some((f) => lower(f) === lower(c))))
        result.push({
          id: `${table.id}(${fk.columns.join(',')})->${target.id}(${targetColumns.join(',')})`,
          name: fk.name,
          from: { table: table.id, columns: fk.columns },
          to: { table: target.id, columns: targetColumns },
          onDelete: fk.onDelete,
          onUpdate: fk.onUpdate,
          cardinality: isUnique ? '1:1' : '1:N',
          optional: fk.columns.some((c) => this.findColumn(table, c)?.nullable),
        })
      }
    }
    return result
  }

  toJSON() {
    return [...this.tables.values()].map((table) => {
      const inKey = (list, column) => list.some((c) => lower(c) === lower(column))
      return {
        id: table.id,
        name: table.name,
        schema: table.schema,
        columns: table.columns.map((column) => ({
          ...column,
          primaryKey: inKey(table.primaryKey?.columns ?? [], column.name),
          foreignKey: table.foreignKeys.some((fk) => inKey(fk.columns, column.name)),
          unique: table.uniques.some((u) => u.columns.length === 1 && sameColumns(u.columns, [column.name])),
        })),
        primaryKey: table.primaryKey,
        uniqueConstraints: table.uniques,
      }
    })
  }
}
