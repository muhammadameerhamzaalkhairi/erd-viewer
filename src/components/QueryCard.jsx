// One query under a hop: how sure we are, the SQL, and the C# it came from.
import CopyButton from './CopyButton.jsx'
import ItemLink from './ItemLink.jsx'
import SqlBlock from './SqlBlock.jsx'

const KINDS = { storedProcedure: 'Stored procedure', rawSql: 'SQL written in C#', linq: 'LINQ' }

function Tables({ title, ids, catalog }) {
  if (!ids.length) return null
  return (
    <p className="query-tables">
      <span>{title}</span>
      {ids.map((id) => {
        const item = catalog.table(id)
        return item ? <ItemLink key={id} item={item} /> : <code key={id}>{id}</code>
      })}
    </p>
  )
}

export default function QueryCard({ query, catalog }) {
  const procedure = query.procedure && (catalog.byId.get(`procedure:${query.procedure}`) ?? null)
  const approximate = query.confidence === 'approximate'
  return (
    <div className="query">
      <div className="query-header">
        <span className={approximate ? 'badge is-approximate' : 'badge'}>{approximate ? 'Approximate (from LINQ)' : 'Exact'}</span>
        <span className="query-kind">
          {KINDS[query.kind]}, line {query.line}
        </span>
        <CopyButton text={query.sql} label="Copy SQL" />
      </div>
      {approximate && <p className="query-note">Approximate SQL generated from LINQ</p>}
      <SqlBlock sql={query.sql} />
      {procedure && (
        <p className="query-tables">
          <span>Opens</span>
          <ItemLink item={procedure} />
        </p>
      )}
      <Tables title="Reads" ids={query.reads} catalog={catalog} />
      <Tables title="Writes" ids={query.writes} catalog={catalog} />
      <details className="query-code">
        <summary>Original C#</summary>
        <pre tabIndex={0}>
          <code>{query.originalCode}</code>
        </pre>
      </details>
    </div>
  )
}
