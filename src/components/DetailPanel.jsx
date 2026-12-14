import { X } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import PanelResizer from './PanelResizer.jsx'
import SqlBlock from './SqlBlock.jsx'

const KIND_NAMES = { view: 'View', procedure: 'Procedure', function: 'Function', trigger: 'Trigger' }

/** Shows the source of the chosen view or routine. */
export default function DetailPanel({ catalog }) {
  const selection = useViewStore((state) => state.selection)
  const select = useViewStore((state) => state.select)
  const clearSelection = useViewStore((state) => state.clearSelection)
  const width = useViewStore((state) => state.panels.detailWidth)
  const setPanels = useViewStore((state) => state.setPanels)
  if (!selection?.module) return null

  const { module } = selection
  return (
    <aside className="detail" style={{ width }} aria-label={`${KIND_NAMES[selection.kind]} details`}>
      <PanelResizer side="right" label="Resize details" width={width} min={320} max={720} onChange={(detailWidth) => setPanels({ detailWidth })} />
      <div className="panel-header">
        <span className="panel-title">{KIND_NAMES[selection.kind]}</span>
        <button type="button" className="icon-button" onClick={clearSelection} aria-label="Close details" title="Close (Esc)">
          <X size={14} strokeWidth={1.75} />
        </button>
      </div>
      <div className="detail-intro">
        <h2>{selection.label}</h2>
        <p>{module.summary}</p>
        {module.calls.length > 0 && (
          <div className="detail-calls">
            <span>Calls</span>
            {module.calls.map((id) => {
              const routine = catalog.findRoutine(id)
              return (
                <button key={id} type="button" className="link" onClick={() => select(routine)}>
                  {routine.label}
                </button>
              )
            })}
          </div>
        )}
      </div>
      {/* The key resets the scroll position for each new item. */}
      <SqlBlock key={selection.key} sql={module.sql} />
    </aside>
  )
}
