import { useEffect, useState } from 'react'
import { ReactFlowProvider } from '@xyflow/react'
import Canvas from './components/Canvas.jsx'
import DetailPanel from './components/DetailPanel.jsx'
import Sidebar from './components/Sidebar.jsx'
import StatusScreen from './components/StatusScreen.jsx'
import { buildCatalog } from './data/catalog.js'
import { schema } from './data/loadSchema.js'
import { useViewStore } from './store/useViewStore.js'
import { createElk } from './utils/elkClient.js'
import { buildGraph } from './utils/graph.js'
import { computeLayout } from './utils/layout.js'

const graph = schema?.tables?.length ? buildGraph(schema) : null
const catalog = graph ? buildCatalog(schema) : null

export default function App() {
  const [layout, setLayout] = useState(null)
  const [error, setError] = useState(null)

  // Layout runs once, when the page loads.
  useEffect(() => {
    if (!graph) return
    useViewStore.getState().init(graph.fingerprint)
    const elk = createElk()
    let cancelled = false
    computeLayout(elk, graph.cards, graph.links)
      .then((result) => !cancelled && setLayout(result))
      .catch((reason) => !cancelled && setError(reason.message ?? String(reason)))
    return () => {
      cancelled = true
      elk.dispose()
    }
  }, [])

  useEffect(() => {
    const onKeyDown = (event) => event.key === 'Escape' && useViewStore.getState().clearSelection()
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [])

  if (!schema) return <StatusScreen title="No schema data" detail="Generate it from sql/database.sql, then reload:" command="npm run parse" />
  if (!graph) return <StatusScreen title="No tables found" detail="The parser found no tables in the SQL file. Check the report printed by:" command="npm run parse" />
  if (error) return <StatusScreen title="The layout could not be computed" detail={error} />
  if (!layout) return <StatusScreen busy title="Arranging tables" detail={`${graph.cards.length} tables, ${graph.links.length} relationships`} />

  return (
    <main className="workspace">
      <Sidebar catalog={catalog} />
      <div className="canvas">
        <ReactFlowProvider>
          <Canvas graph={graph} layout={layout} />
        </ReactFlowProvider>
      </div>
      <DetailPanel catalog={catalog} />
    </main>
  )
}
