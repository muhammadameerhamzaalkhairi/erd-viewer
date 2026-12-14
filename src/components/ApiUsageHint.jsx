// While a table is pointed at: the endpoints that touch it.
import { Panel } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { accessText } from '../data/apiUsage.js'
import EndpointName from './EndpointName.jsx'

const SHOWN = 8

export default function ApiUsageHint({ catalog }) {
  const table = useViewStore((state) => (state.hover?.kind === 'table' ? state.hover : null))
  if (!table || !catalog.apis) return null
  const entries = catalog.apis.byTable.get(table.id) ?? []
  const count = `used by ${entries.length} ${entries.length === 1 ? 'endpoint' : 'endpoints'}`

  return (
    <Panel position="bottom-left" className="usage-hint">
      <div className="legend-title">
        {table.label}: {entries.length ? count : 'no endpoint uses it'}
      </div>
      <ul>
        {entries.slice(0, SHOWN).map((entry) => (
          <li key={entry.item.key}>
            <EndpointName item={entry.item} />
            <span className="used-note">{accessText(entry)}</span>
          </li>
        ))}
      </ul>
      {entries.length > SHOWN && <div>and {entries.length - SHOWN} more: click the table for all</div>}
    </Panel>
  )
}
