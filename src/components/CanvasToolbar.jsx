import { Panel, useReactFlow, useViewportStore } from '@xyflow/react'
import { Maximize, Minus, Plus, RotateCcw, Search, Workflow } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import { useFitAll } from '../utils/view.js'

const icon = { size: 14, strokeWidth: 1.75 }
const EDGE_MODES = [
  ['smart', 'Smart', 'Lines inside a module; faint between modules; hub lines on hover'],
  ['all', 'All edges', 'Every relationship line'],
  ['hover', 'Hover only', 'Lines only for what you point at or pick'],
]

export default function CanvasToolbar({ onReset, hasApis }) {
  const { zoomIn, zoomOut, zoomTo } = useReactFlow()
  const fitAll = useFitAll()
  const edgeMode = useViewStore((state) => state.panels.edgeMode)
  const setPanels = useViewStore((state) => state.setPanels)
  const setSearchOpen = useViewStore((state) => state.setSearchOpen)
  const flowOpen = useViewStore((state) => state.flowOpen)
  const toggleFlow = () => {
    const { setFlowOpen, selection, select } = useViewStore.getState()
    setFlowOpen(!flowOpen)
    // The canvas changes height, so frame the endpoint's tables again.
    if (selection?.kind === 'endpoint') select(selection)
  }
  const zoom = useViewportStore((state) => Math.round(state.transform[2] * 100))

  return (
    <Panel position="top-right" className="toolbar">
      <button type="button" onClick={() => setSearchOpen(true)} aria-label="Search" title="Search (Ctrl+K)">
        <Search {...icon} /> <span className="toolbar-label">Search</span> <kbd>Ctrl K</kbd>
      </button>
      <span className="toolbar-divider" />
      <span className="toolbar-group" role="group" aria-label="Relationship lines">
        {EDGE_MODES.map(([mode, label, title]) => (
          <button key={mode} type="button" aria-pressed={edgeMode === mode} title={title} onClick={() => setPanels({ edgeMode: mode })}>
            {label}
          </button>
        ))}
      </span>
      <span className="toolbar-divider" />
      {hasApis && (
        <>
          <span className="toolbar-group">
            <button type="button" aria-pressed={flowOpen} aria-label="API Flow" title="Show the selected endpoint as a flow diagram" onClick={toggleFlow}>
              <Workflow {...icon} /> <span className="toolbar-label">API Flow</span>
            </button>
          </span>
          <span className="toolbar-divider" />
        </>
      )}
      <button type="button" onClick={() => zoomOut()} aria-label="Zoom out" title="Zoom out">
        <Minus {...icon} />
      </button>
      <button type="button" className="toolbar-zoom" onClick={() => zoomTo(1)} title="Zoom to 100%">
        {zoom}%
      </button>
      <button type="button" onClick={() => zoomIn()} aria-label="Zoom in" title="Zoom in">
        <Plus {...icon} />
      </button>
      <span className="toolbar-divider" />
      <button type="button" onClick={fitAll} aria-label="Fit" title="Fit all tables on screen (F)">
        <Maximize {...icon} /> <span className="toolbar-label">Fit</span>
      </button>
      <button type="button" onClick={onReset} aria-label="Reset layout" title="Restore the automatic layout">
        <RotateCcw {...icon} /> <span className="toolbar-label">Reset layout</span>
      </button>
    </Panel>
  )
}
