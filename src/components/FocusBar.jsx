import { Panel } from '@xyflow/react'
import { X } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'

const LEVELS = [1, 2, 3]

/** Shown while only one table's neighbourhood is on the canvas. */
export default function FocusBar({ catalog }) {
  const focus = useViewStore((state) => state.focus)
  const links = useViewStore((state) => state.links)
  const setFocus = useViewStore((state) => state.setFocus)
  const exitFocus = useViewStore((state) => state.exitFocus)
  if (!focus) return null

  return (
    <Panel position="bottom-center" className="focus-bar">
      <span>
        <strong>{catalog.table(focus.id).label}</strong>: {focus.ids.size} tables
      </span>
      <span className="levels" role="group" aria-label="Levels of neighbours">
        Levels
        {LEVELS.map((depth) => (
          <button key={depth} type="button" aria-pressed={focus.depth === depth} onClick={() => setFocus(focus.id, depth, links)}>
            {depth}
          </button>
        ))}
      </span>
      <button type="button" className="button" onClick={exitFocus}>
        <X size={14} strokeWidth={1.75} aria-hidden="true" /> Exit focus
      </button>
    </Panel>
  )
}
