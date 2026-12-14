import { PanelRightClose, PanelRightOpen, X } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import ClusterDetail from './ClusterDetail.jsx'
import EndpointDetail from './EndpointDetail.jsx'
import ModuleDetail from './ModuleDetail.jsx'
import PanelResizer from './PanelResizer.jsx'
import TableDetail from './TableDetail.jsx'

const KIND_NAMES = { cluster: 'Module', table: 'Table', view: 'View', procedure: 'Procedure', function: 'Function', trigger: 'Trigger', endpoint: 'Endpoint' }
const icon = { size: 14, strokeWidth: 1.75, 'aria-hidden': true }

/** Everything about the locked item. Hover does not change it. */
export default function DetailPanel({ catalog }) {
  const selection = useViewStore((state) => state.selection)
  const clearSelection = useViewStore((state) => state.clearSelection)
  const { detailWidth: width, detailOpen } = useViewStore((state) => state.panels)
  const setPanels = useViewStore((state) => state.setPanels)
  if (!selection) return null

  if (!detailOpen) {
    return (
      <aside className="detail-rail" aria-label="Details">
        <button type="button" className="icon-button" onClick={() => setPanels({ detailOpen: true })} aria-label="Show details" title="Show details">
          <PanelRightOpen {...icon} />
        </button>
      </aside>
    )
  }

  const Body = { table: TableDetail, cluster: ClusterDetail, endpoint: EndpointDetail }[selection.kind] ?? ModuleDetail
  const name = selection.object.background ? 'Background job' : KIND_NAMES[selection.kind]
  return (
    <aside className="detail" style={{ width }} aria-label={`${name} details`}>
      <PanelResizer side="right" label="Resize details" width={width} min={320} max={720} onChange={(detailWidth) => setPanels({ detailWidth })} />
      <div className="panel-header">
        <span className="panel-title">{name}</span>
        <span className="panel-actions">
          <button type="button" className="icon-button" onClick={() => setPanels({ detailOpen: false })} aria-label="Collapse details" title="Collapse details">
            <PanelRightClose {...icon} />
          </button>
          <button type="button" className="icon-button" onClick={clearSelection} aria-label="Close details" title="Close (Esc)">
            <X {...icon} />
          </button>
        </span>
      </div>
      {/* The key resets the scroll position for each new item. */}
      <div className="detail-body" key={selection.key}>
        <Body item={selection} catalog={catalog} />
      </div>
    </aside>
  )
}
