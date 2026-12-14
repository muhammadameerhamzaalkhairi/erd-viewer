import { Panel } from '@xyflow/react'
import { KeyRound, Link2 } from 'lucide-react'
import { MANY_PATH, ONE_PATH } from './EdgeMarkers.jsx'

const LineEnd = ({ path }) => (
  <svg width="24" height="12" viewBox="-12 0 24 12" aria-hidden="true">
    <path d={`M-12 6H12 ${path}`} fill="none" stroke="currentColor" />
  </svg>
)

export default function Legend({ tableCount, relationshipCount }) {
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
    </Panel>
  )
}
