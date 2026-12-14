import { Panel, useReactFlow, useViewportStore } from '@xyflow/react'
import { Maximize, Minus, Plus, RotateCcw } from 'lucide-react'
import { useFitAll } from '../utils/view.js'

const icon = { size: 14, strokeWidth: 1.75 }

export default function CanvasToolbar({ onReset }) {
  const { zoomIn, zoomOut, zoomTo } = useReactFlow()
  const fitAll = useFitAll()
  const zoom = useViewportStore((state) => Math.round(state.transform[2] * 100))

  return (
    <Panel position="top-right" className="toolbar">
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
      <button type="button" onClick={fitAll} title="Fit all tables on screen">
        <Maximize {...icon} /> Fit
      </button>
      <button type="button" onClick={onReset} title="Restore the automatic layout">
        <RotateCcw {...icon} /> Reset layout
      </button>
    </Panel>
  )
}
