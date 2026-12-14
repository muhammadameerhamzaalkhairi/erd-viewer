import { LinkList } from './DetailSection.jsx'

/** The tables of one module. */
export default function ClusterDetail({ item, catalog }) {
  const tables = item.object.tables.map(catalog.table)
  return (
    <>
      <div className="detail-intro">
        <h2>{item.label}</h2>
        <p>Tables that are closely linked by foreign keys.</p>
      </div>
      <LinkList title="Tables" items={tables} />
    </>
  )
}
