import { memo } from 'react'
import { Handle, Position, useViewportStore } from '@xyflow/react'
import { ChevronDown, ChevronUp, KeyRound, Link2 } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import { roleOf } from '../utils/highlight.js'
import { cardHeight, overviewLabel, visibleColumns } from '../utils/graph.js'

// Below this zoom the columns are unreadable, so the card shows its name large.
const OVERVIEW_ZOOM = 0.45
const isOverview = (state) => state.transform[2] < OVERVIEW_ZOOM

const ROLE_TAGS = { read: 'read', via: 'read via view', write: 'write', both: 'read, write', fires: 'fires on', proc: 'read via procedure', procwrite: 'write via procedure' }

function columnTitle(column) {
  const facts = [column.nullable ? 'nullable' : 'not null']
  if (column.primaryKey) facts.unshift('primary key')
  if (column.foreignKey) facts.unshift('foreign key')
  return `${column.name} ${column.type} (${facts.join(', ')})`
}

function TableNode({ data }) {
  const { card, expanded } = data
  const overview = useViewportStore(isOverview)
  const toggleExpanded = useViewStore((state) => state.toggleExpanded)
  // Selecting a string means only cards whose own state changes are redrawn.
  const role = useViewStore((state) => roleOf(state, card.id))
  const match = useViewStore((state) => (state.selection?.id === card.id ? state.selection.column : undefined))
  const hidden = card.columns.length - card.collapsedCount
  const label = overview && overviewLabel(card.name, card.width, cardHeight(card, expanded))

  return (
    <div className={`card${role ? ` is-${role}` : ''}${overview ? ' is-overview' : ''}`} style={{ width: card.width }}>
      <div className="card-header" title={card.id}>
        {card.schema && <span className="card-schema">{card.schema}.</span>}
        <span className="card-name">{card.name}</span>
        {ROLE_TAGS[role] && <span className="card-tag">{ROLE_TAGS[role]}</span>}
      </div>
      <div className="card-body">
        {visibleColumns(card, expanded).map((column) => (
          <div className={column.name === match ? 'card-row is-match' : 'card-row'} key={column.name} title={columnTitle(column)}>
            {/* One anchor per key column, so each line starts and ends on its own row. */}
            {(column.primaryKey || card.referenced.includes(column.name)) && (
              <Handle type="source" id={column.name} position={Position.Right} isConnectable={false} />
            )}
            {column.foreignKey && <Handle type="target" id={column.name} position={Position.Left} isConnectable={false} />}
            <span className="card-key">
              {column.primaryKey && <KeyRound size={11} strokeWidth={2} aria-label="primary key" />}
              {column.foreignKey && <Link2 size={11} strokeWidth={2} aria-label="foreign key" />}
            </span>
            <span className={column.primaryKey ? 'card-column is-primary' : 'card-column'}>{column.name}</span>
            <span className="card-type">{column.type}</span>
          </div>
        ))}
        {card.collapsible && (
          <button type="button" className="card-toggle nodrag" onClick={(event) => {
              // Expanding is not choosing the table.
              event.stopPropagation()
              toggleExpanded(card.id)
            }} aria-expanded={expanded}>
            {expanded ? <ChevronUp size={12} strokeWidth={2} /> : <ChevronDown size={12} strokeWidth={2} />}
            {expanded ? 'Show fewer columns' : `Show all ${card.columns.length} columns (${hidden} more)`}
          </button>
        )}
      </div>
      {label && (
        <div className="card-overview" style={{ fontSize: label.size }} aria-hidden="true">
          {label.lines.map((line) => <span key={line}>{line}</span>)}
        </div>
      )}
    </div>
  )
}

export default memo(TableNode)
