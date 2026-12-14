import { Focus } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import { LinkList, Section } from './DetailSection.jsx'
import ItemLink from './ItemLink.jsx'
import UsedByApis from './UsedByApis.jsx'

const columns = (list) => list.join(', ')

function Columns({ table, match }) {
  return (
    <table className="columns">
      <thead>
        <tr>
          <th>Column</th>
          <th>Type</th>
          <th>Notes</th>
        </tr>
      </thead>
      <tbody>
        {table.columns.map((column) => {
          const notes = [
            column.primaryKey && 'PK',
            column.foreignKey && 'FK',
            column.unique && 'unique',
            column.identity && 'auto number',
            column.nullable ? 'optional' : 'required',
            column.default && `default ${column.default}`,
          ].filter(Boolean)
          return (
            <tr
              key={column.name}
              className={column.name === match ? 'is-match' : undefined}
              ref={column.name === match ? (row) => row?.scrollIntoView({ block: 'nearest' }) : undefined}
            >
              <td>{column.name}</td>
              {column.computed ? <td>computed: {column.computed}</td> : <td className="column-type">{column.type}</td>}
              <td>{notes.join(', ')}</td>
            </tr>
          )
        })}
      </tbody>
    </table>
  )
}

function Keys({ table }) {
  return (
    <ul className="facts">
      <li>
        <span>Primary key</span> {table.primaryKey ? columns(table.primaryKey.columns) : 'none'}
      </li>
      {table.uniqueConstraints.map((unique, i) => (
        <li key={i}>
          <span>Unique</span> {columns(unique.columns)}
        </li>
      ))}
    </ul>
  )
}

/** One line per foreign key, naming the table at the other end. */
function Relationships({ title, list, otherEnd, describe, catalog }) {
  return (
    <Section title={title} count={list.length}>
      {list.length === 0 && <p className="none">None</p>}
      <ul className="facts">
        {list.map((r) => (
          <li key={r.id}>
            <ItemLink item={catalog.table(r[otherEnd].table)} />
            <span>
              {describe(r)} ({r.cardinality}
              {r.onDelete !== 'NO ACTION' && `, on delete ${r.onDelete.toLowerCase()}`})
            </span>
          </li>
        ))}
      </ul>
    </Section>
  )
}

export default function TableDetail({ item, catalog }) {
  const table = item.object
  const detail = catalog.tableDetail(table.id)
  const links = useViewStore((state) => state.links)
  const setFocus = useViewStore((state) => state.setFocus)
  const select = useViewStore((state) => state.select)
  const focused = useViewStore((state) => state.focus?.id === table.id)

  const focusHere = () => {
    select(item, { pan: false })
    setFocus(table.id, 1, links)
  }

  return (
    <>
      <div className="detail-intro">
        <h2>{item.label}</h2>
        <p>
          {table.columns.length} columns. Refers to {detail.outgoing.length}, referred to by {detail.incoming.length}.
        </p>
        <button type="button" className="button" onClick={focusHere} disabled={focused}>
          <Focus size={14} strokeWidth={1.75} aria-hidden="true" />
          {focused ? 'Focused' : 'Focus on this table'}
        </button>
      </div>
      <Section title="Columns" count={table.columns.length}>
        <Columns table={table} match={item.column} />
      </Section>
      <Section title="Keys">
        <Keys table={table} />
      </Section>
      <Relationships
        title="Refers to"
        list={detail.outgoing}
        otherEnd="to"
        catalog={catalog}
        describe={(r) => `${columns(r.from.columns)} → ${columns(r.to.columns)}`}
      />
      <Relationships
        title="Referred to by"
        list={detail.incoming}
        otherEnd="from"
        catalog={catalog}
        describe={(r) => `${columns(r.from.columns)} → ${columns(r.to.columns)}`}
      />
      <LinkList title="Written by" items={detail.writtenBy} />
      <LinkList title="Read by" items={detail.readBy} />
      {detail.readViaViewBy.length > 0 && <LinkList title="Read through a view by" items={detail.readViaViewBy} />}
      {detail.triggers.length > 0 && <LinkList title="Triggers on this table" items={detail.triggers} />}
      {catalog.apis && <UsedByApis entries={catalog.apis.byTable.get(table.id) ?? []} />}
    </>
  )
}
