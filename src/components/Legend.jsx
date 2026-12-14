import { Panel } from '@xyflow/react'
import { KeyRound, Link2 } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import { activeItem } from '../utils/highlight.js'
import { MANY_PATH, ONE_PATH } from './EdgeMarkers.jsx'

const LineEnd = ({ path }) => (
  <svg width="24" height="12" viewBox="-12 0 24 12" aria-hidden="true">
    <path d={`M-12 6H12 ${path}`} fill="none" stroke="currentColor" />
  </svg>
)

// Drawn like the card markers: outline, dashed outline, filled.
const Swatch = ({ role }) => (
  <svg width="20" height="12" aria-hidden="true">
    <rect className={`swatch is-${role}`} x="1" y="1" width="18" height="10" rx="2" />
  </svg>
)

export default function Legend({ tableCount, relationshipCount }) {
  // The kind of item whose reads and writes are marked, if any.
  const access = useViewStore((state) => {
    const item = activeItem(state)
    return item && item.dim && item.kind !== 'table' && item.kind !== 'cluster' ? item.kind : null
  })

  return (
    <Panel position="top-left" className="legend">
      <div className="legend-title">
        {tableCount} tables, {relationshipCount} relationships
      </div>
      <div className="legend-items">
        <span><LineEnd path={ONE_PATH} /> one</span>
        <span><LineEnd path={MANY_PATH} /> many</span>
        <span><KeyRound size={11} strokeWidth={2} /> primary key</span>
        <span><Link2 size={11} strokeWidth={2} /> foreign key</span>
      </div>
      {access && (
        <div className="legend-items legend-access">
          <span><Swatch role="read" /> read</span>
          <span><Swatch role="via" /> {access === 'endpoint' ? 'via procedure' : 'read via view'}</span>
          <span><Swatch role="write" /> write</span>
        </div>
      )}
    </Panel>
  )
}
