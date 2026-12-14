import { useEffect, useState } from 'react'
import { ReactFlowProvider } from '@xyflow/react'
import Canvas from './components/Canvas.jsx'
import DetailPanel from './components/DetailPanel.jsx'
import FlowPanel from './components/FlowPanel.jsx'
import SearchDialog from './components/SearchDialog.jsx'
import Sidebar from './components/Sidebar.jsx'
import StatusScreen from './components/StatusScreen.jsx'
import { buildApiCatalog } from './data/apiCatalog.js'
import { buildCatalog } from './data/catalog.js'
import { api } from './data/loadApi.js'
import { schema } from './data/loadSchema.js'
import { useViewStore } from './store/useViewStore.js'
import { getElk } from './utils/elkClient.js'
import { buildGraph } from './utils/graph.js'
import { computeClusterLayout } from './utils/clusterLayout.js'

// A schema.json written by another parser version may not have the expected shape.
const supported = schema?.formatVersion === 1
const graph = supported && schema.tables.length ? buildGraph(schema) : null
const catalog = graph ? buildCatalog(schema, graph.clusters) : null

if (catalog) {
  catalog.apis = api?.formatVersion === 1 ? buildApiCatalog(api, catalog.findRoutine) : null
  catalog.apiProblem = api ? 'api.json is out of date. Run npm run scan:api.' : 'No API data yet. Run npm run scan:api.'
  catalog.apis?.items.forEach((item) => catalog.byId.set(item.key, item))
}

export default function App() {
  const [layout, setLayout] = useState(null)
  const [error, setError] = useState(null)
  const searchOpen = useViewStore((state) => state.searchOpen)
  const flowOpen = useViewStore((state) => state.flowOpen)

  // Layout runs when the page loads, and again for "Reset layout".
  const layoutVersion = useViewStore((state) => state.layoutVersion)
  useEffect(() => {
    if (!graph) return
    useViewStore.getState().init(graph.fingerprint, graph.links)
    let cancelled = false
    computeClusterLayout(getElk(), graph.cards, graph.links, graph.clusters)
      .then((result) => !cancelled && setLayout(result))
      .catch((reason) => !cancelled && setError(reason.message ?? String(reason)))
    return () => {
      cancelled = true
    }
  }, [layoutVersion])

  useEffect(() => {
    // Ctrl+K searches. Esc steps back one level: first the selection, then focus mode.
    const onKeyDown = (event) => {
      const state = useViewStore.getState()
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') {
        event.preventDefault()
        state.setSearchOpen(true)
        return
      }
      // An open dialog handles its own Esc.
      if (event.key !== 'Escape' || document.querySelector('dialog[open]')) return
      if (state.selection) state.clearSelection()
      else state.exitFocus()
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [])

  if (!schema) return <StatusScreen title="No schema data" detail="Generate it from sql/database.sql, then reload:" command="npm run parse" />
  if (schema && !supported) return <StatusScreen title="Schema data is out of date" detail="Regenerate it from sql/database.sql, then reload:" command="npm run parse" />
  if (!graph) return <StatusScreen title="No tables found" detail="The parser found no tables in the SQL file. Check the report printed by:" command="npm run parse" />
  if (error) return <StatusScreen title="The layout could not be computed" detail={error} />
  if (!layout) return <StatusScreen busy title="Arranging tables" detail={`${graph.cards.length} tables, ${graph.links.length} relationships`} />

  return (
    <main className="workspace">
      <Sidebar catalog={catalog} />
      <div className="canvas">
        <div className="canvas-board">
          <ReactFlowProvider>
            <Canvas graph={graph} layout={layout} catalog={catalog} />
          </ReactFlowProvider>
        </div>
        {flowOpen && catalog.apis && <FlowPanel catalog={catalog} />}
      </div>
      <DetailPanel catalog={catalog} />
      {searchOpen && <SearchDialog catalog={catalog} />}
    </main>
  )
}
