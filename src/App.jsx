import { useEffect, useState } from 'react'
import { ReactFlowProvider } from '@xyflow/react'
import Canvas from './components/Canvas.jsx'
import StatusScreen from './components/StatusScreen.jsx'
import { schema } from './data/loadSchema.js'
import { useViewStore } from './store/useViewStore.js'
import { createElk } from './utils/elkClient.js'
import { buildGraph } from './utils/graph.js'
import { computeLayout } from './utils/layout.js'

const graph = schema?.tables?.length ? buildGraph(schema) : null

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

  if (!schema) return <StatusScreen title="No schema data" detail="Generate it from sql/database.sql, then reload:" command="npm run parse" />
  if (!graph) return <StatusScreen title="No tables found" detail="The parser found no tables in the SQL file. Check the report printed by:" command="npm run parse" />
  if (error) return <StatusScreen title="The layout could not be computed" detail={error} />
  if (!layout) return <StatusScreen busy title="Arranging tables" detail={`${graph.cards.length} tables, ${graph.links.length} relationships`} />

  return (
    <main className="workspace">
      <ReactFlowProvider>
        <Canvas graph={graph} layout={layout} />
      </ReactFlowProvider>
    </main>
  )
}
