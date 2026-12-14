// How entity classes map to tables, columns and relationships (DbContext, fluent
// configuration and data annotations).
import { closing, compact, is, isId, skipGeneric } from './cursor.js'
import { typeName } from './project.js'

const COLLECTIONS = new Set(['ICollection', 'List', 'IList', 'IEnumerable', 'HashSet', 'IReadOnlyCollection', 'IReadOnlyList'])

/** Property names picked by "e => e.Id" or "e => new { e.A, e.B }". */
function selected(file, open) {
  const names = []
  for (let i = open + 1; i < closing(file, open); i++) {
    const token = file.tokens[i]
    if (is(file.tokens[i - 1], '.') && isId(token)) names.push(token.value)
    else if (token.type === 'str') names.push(token.value)
  }
  return names
}

/** The chain calls inside one statement: [{ name, typeArg, open }]. */
function chainCalls(file, from, to) {
  const calls = []
  for (let i = from; i < to; i++) {
    if (is(file.tokens[i - 1], '.') && isId(file.tokens[i])) {
      const generic = skipGeneric(file, i + 1)
      const open = generic ?? i + 1
      if (!is(file.tokens[open], '(')) continue
      calls.push({ name: file.tokens[i].value, typeArg: generic ? compact(file, i + 2, generic - 1) : null, open })
      i = closing(file, open)
    }
  }
  return calls
}

function statements(file, from, to) {
  const list = []
  let start = from
  for (let i = from; i < to; i++) {
    if (is(file.tokens[i], '(') || is(file.tokens[i], '[') || is(file.tokens[i], '{')) i = closing(file, i)
    else if (is(file.tokens[i], ';')) {
      list.push([start, i])
      start = i + 1
    }
  }
  return list
}

/** Every configuration block: { entity, file, from, to }. */
function configurations(project) {
  const blocks = []
  for (const file of project.files) {
    const { tokens } = file
    for (let i = 0; i < tokens.length; i++) {
      // modelBuilder.Entity<X>(entity => { ... })
      if (!isId(tokens[i], 'Entity') || !is(tokens[i - 1], '.') || !is(tokens[i + 1], '<')) continue
      const generic = skipGeneric(file, i + 1)
      if (!generic || !is(tokens[generic], '(')) continue
      const end = closing(file, generic)
      let open = generic
      while (open < end && !is(tokens[open], '{')) open++
      if (open < end) blocks.push({ entity: typeName(compact(file, i + 2, generic - 1)).name, file, from: open + 1, to: closing(file, open) })
      else blocks.push({ entity: typeName(compact(file, i + 2, generic - 1)).name, file, from: i - 2, to: end + 1, inline: true })
    }
  }
  for (const type of project.types.values()) {
    const base = type.bases.find((b) => b.startsWith('IEntityTypeConfiguration<'))
    const configure = base && type.methods.find((m) => m.name === 'Configure')
    if (configure?.body) blocks.push({ entity: typeName(typeName(base).args[0]).name, file: configure.file, from: configure.body[0], to: configure.body[1] })
  }
  return blocks
}

export function buildDbModel(project, names) {
  const contexts = [...project.types.values()].filter((t) =>
    project.lineage(t.name).some((c) => c.bases.some((b) => typeName(b).name.endsWith('DbContext'))),
  )
  const sets = new Map()
  for (const context of contexts) {
    for (const property of context.properties) {
      const type = typeName(property.type)
      if (type.name === 'DbSet') sets.set(property.name, typeName(type.args[0]).name)
    }
  }

  const config = new Map()
  const settings = (entity) => {
    if (!config.has(entity)) config.set(entity, { table: null, view: null, key: [], columns: new Map(), relations: [] })
    return config.get(entity)
  }

  for (const block of configurations(project)) {
    const { file } = block
    const target = settings(block.entity)
    const list = block.inline ? [[block.from, block.to]] : statements(file, block.from, block.to)
    for (const [from, to] of list) {
      const calls = chainCalls(file, from, to)
      const call = (name) => calls.find((c) => c.name === name)
      const literal = (c) => (c && file.tokens[c.open + 1]?.type === 'str' ? file.tokens[c.open + 1].value : null)
      if (call('ToTable')) target.table = literal(call('ToTable')) ?? target.table
      if (call('ToView')) target.view = literal(call('ToView')) ?? target.view
      const property = call('Property')
      if (property) {
        const [name] = selected(file, property.open)
        const column = literal(call('HasColumnName'))
        if (name && column) target.columns.set(name, column)
        continue
      }
      if (call('HasKey')) target.key = selected(file, call('HasKey').open)
      const foreign = call('HasForeignKey')
      const one = call('HasOne')
      const many = call('HasMany')
      if (foreign && (one || many)) {
        const inverse = call('WithOne') ?? call('WithMany')
        const principalKey = call('HasPrincipalKey')
        target.relations.push({
          navigation: selected(file, (one ?? many).open)[0] ?? null,
          inverse: inverse ? selected(file, inverse.open)[0] ?? null : null,
          foreignKey: selected(file, foreign.open),
          principalKey: principalKey ? selected(file, principalKey.open) : null,
          // HasMany(...) declares the relationship from the principal's side.
          fromPrincipal: !!many,
          dependent: foreign.typeArg ? typeName(foreign.typeArg).name : null,
        })
      }
    }
  }

  const entities = new Map()
  const isEntity = (name) => config.has(name) || [...sets.values()].includes(name)
  const annotation = (attributes, name, file) => {
    const found = attributes.find((a) => a.name === name)
    if (!found?.args.length) return null
    const token = file.tokens[found.args[0][0]]
    return token.type === 'str' ? token.value : null
  }

  for (const name of new Set([...sets.values(), ...config.keys()])) {
    const type = project.types.get(name)
    const own = settings(name)
    const tableName = own.table ?? (type && annotation(type.attributes, 'Table', type.file))
    let table = tableName ? names.table(tableName) : null
    let view = own.view ? names.view(own.view) : null
    if (!table && !view) {
      const setName = [...sets].find(([, entity]) => entity === name)?.[0]
      const candidates = tableName || own.view ? [] : [name, setName].filter(Boolean)
      for (const candidate of candidates) table ??= names.similar('table', candidate)
      for (const candidate of candidates) if (!table) view ??= names.similar('view', candidate)
      // "FROM" names that exist under the other kind, such as ToTable on a view.
      if (tableName) view = names.view(tableName)
      if (!table && !view && (tableName || own.view || setName)) {
        project.warn('unresolved-entity', `Entity "${name}" could not be matched to a table or view${tableName ? ` ("${tableName}")` : ''}`, type?.file.path, type?.line)
      }
    }

    const columns = new Map()
    const navigations = new Map()
    for (const t of project.lineage(name)) {
      for (const property of t.properties) {
        const declared = typeName(property.type)
        const collection = COLLECTIONS.has(declared.name)
        const target = collection ? typeName(declared.args[0]).name : declared.name
        if (isEntity(target)) navigations.set(property.name, { target, collection })
        else if (!property.modifiers.includes('static')) {
          const column = own.columns.get(property.name) ?? annotation(property.attributes, 'Column', t.file) ?? names.column(table ?? view, property.name)
          columns.set(property.name, column ?? property.name)
        }
        if (property.attributes.some((a) => a.name === 'Key') && !own.key.includes(property.name)) own.key.push(property.name)
      }
    }
    const key = own.key.length ? own.key : [...columns.keys()].filter((p) => p === 'Id' || p === `${name}Id`)
    entities.set(name, { name, table, view, id: table ?? view, columns, navigations, key })
  }

  const columnOf = (entity, property) => entities.get(entity)?.columns.get(property) ?? property

  /** Column pairs joining `entity` to the entity its navigation points at. */
  const joinColumns = (entityName, navigation) => {
    const entity = entities.get(entityName)
    const nav = entity?.navigations.get(navigation)
    if (!nav) return null
    const other = entities.get(nav.target)

    const pairs = (dependent, principal, relation) => {
      const principalKey = relation.principalKey ?? entities.get(principal)?.key ?? []
      return relation.foreignKey.map((fk, i) => ({ dependent: columnOf(dependent, fk), principal: columnOf(principal, principalKey[i] ?? fk) }))
    }
    // A relationship can be configured on either of the two entities.
    for (const [ownerName, owner] of [[entityName, config.get(entityName)], [nav.target, config.get(nav.target)]]) {
      for (const relation of owner?.relations ?? []) {
        const isSelf = ownerName === entityName && relation.navigation === navigation
        const isInverse = ownerName === nav.target && relation.inverse === navigation
        if (!isSelf && !isInverse) continue
        const otherName = ownerName === entityName ? nav.target : entityName
        const dependent = relation.dependent ?? (relation.fromPrincipal ? otherName : ownerName)
        const principal = dependent === ownerName ? otherName : ownerName
        const list = pairs(dependent, principal, relation)
        const hereIsDependent = dependent === entityName && !(nav.collection && dependent === principal)
        return list.map((p) => (hereIsDependent ? { here: p.dependent, there: p.principal, optional: true } : { here: p.principal, there: p.dependent }))
      }
    }
    // No configuration: use the database's own foreign key between the two tables.
    const candidates = names.relationships.filter((r) =>
      nav.collection ? r.from.table === other?.id && r.to.table === entity.id : r.from.table === entity.id && r.to.table === other?.id,
    )
    const wanted = `${navigation}id`.toLowerCase()
    const relationship = candidates.length > 1 ? candidates.find((r) => r.from.columns[0].replace(/_/g, '').toLowerCase() === wanted) ?? candidates[0] : candidates[0]
    if (!relationship) return null
    const [here, there] = nav.collection ? [relationship.to.columns, relationship.from.columns] : [relationship.from.columns, relationship.to.columns]
    return here.map((column, i) => ({ here: column, there: there[i], optional: !nav.collection }))
  }

  return { sets, entities, joinColumns, isContext: (name) => contexts.some((c) => c.name === name) }
}
