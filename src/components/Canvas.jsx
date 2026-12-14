import { useCallback, useEffect, useRef, useState } from 'react'
import { Background, BackgroundVariant, MiniMap, Position, ReactFlow, useNodesState } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { cardHeight } from '../utils/graph.js'
import { placeCards } from '../utils/positions.js'
import { MAX_ZOOM, MIN_ZOOM, useFitAll, useFocusTables } from '../utils/view.js'
import CanvasToolbar from './CanvasToolbar.jsx'
import EdgeMarkers from './EdgeMarkers.jsx'
import Legend from './Legend.jsx'
import RelationEdge from './RelationEdge.jsx'
import TableNode from './TableNode.jsx'

// Defined outside the component so React Flow does not re-register them.
const nodeTypes = { table: TableNode }
const edgeTypes = { relation: RelationEdge }

function makeNode(card, position, home, expanded) {
  const height = cardHeight(card, expanded)
  return {
    id: card.id,
    type: 'table',
    position,
    width: card.width,
    height,
    data: { card, expanded, home },
    // Lets edges be drawn to cards that are off screen and therefore not mounted.
    handles: [
      { type: 'target', position: Position.Left, x: 0, y: 16, width: 1, height: 1 },
      { type: 'source', position: Position.Right, x: card.width - 1, y: 16, width: 1, height: 1 },
    ],
    ariaLabel: `Table ${card.name}`,
  }
}

const makeEdges = (links, routes) =>
  links.map((link) => ({
    id: link.id,
    type: 'relation',
    source: link.parent,
    target: link.child,
    data: { link, route: routes[link.id] },
    focusable: false,
    selectable: false,
  }))

export default function Canvas({ graph, layout }) {
  const [nodes, setNodes, onNodesChange] = useNodesState([])
  const [edges] = useState(() => makeEdges(graph.links, layout.routes))
  const expanded = useViewStore((state) => state.expanded)
  const dragged = useViewStore((state) => state.dragged)
  const savePositions = useViewStore((state) => state.savePositions)
  const resetLayout = useViewStore((state) => state.resetLayout)
  const fitAll = useFitAll()
  const focusTables = useFocusTables()
  const selection = useViewStore((state) => state.selection)
  const clearSelection = useViewStore((state) => state.clearSelection)
  const container = useRef(null)

  // Bring the chosen tables into view. Waiting two frames lets the canvas take
  // its new width first, because the detail panel may have just opened.
  useEffect(() => {
    if (!selection) return
    let frame = requestAnimationFrame(() => {
      frame = requestAnimationFrame(() => {
        const { clientWidth, clientHeight } = container.current
        focusTables(Object.keys(selection.roles), clientWidth, clientHeight)
      })
    })
    return () => cancelAnimationFrame(frame)
  }, [selection, focusTables])

  const roles = selection?.roles
  const minimapColor = useCallback((node) => (roles?.[node.id] ? 'var(--accent)' : '#71717a'), [roles])

  // Only cards whose position or size changed get a new object, so the rest do not re-render.
  useEffect(() => {
    const placed = placeCards(graph.cards, layout.positions, dragged, expanded)
    setNodes((current) => {
      const previous = new Map(current.map((node) => [node.id, node]))
      return graph.cards.map((card) => {
        const node = previous.get(card.id)
        const position = placed[card.id]
        const isExpanded = !!expanded[card.id]
        if (node && node.data.expanded === isExpanded && node.position.x === position.x && node.position.y === position.y) {
          return node
        }
        const next = makeNode(card, position, layout.positions[card.id], isExpanded)
        // An expanded card must cover any line that runs behind it.
        return { ...next, zIndex: isExpanded ? 1 : 0 }
      })
    })
  }, [graph, layout, dragged, expanded, setNodes])

  const onNodeDragStop = useCallback((_event, _node, moved) => savePositions(moved), [savePositions])
  const onReset = useCallback(() => {
    resetLayout()
    requestAnimationFrame(fitAll)
  }, [resetLayout, fitAll])

  if (!nodes.length) return null

  return (
    <ReactFlow
      ref={container}
      onPaneClick={clearSelection}
      nodes={nodes}
      edges={edges}
      nodeTypes={nodeTypes}
      edgeTypes={edgeTypes}
      onNodesChange={onNodesChange}
      onNodeDragStop={onNodeDragStop}
      forceColorMode="dark"
      minZoom={MIN_ZOOM}
      maxZoom={MAX_ZOOM}
      onInit={() => requestAnimationFrame(fitAll)}
      attributionPosition="bottom-left"
      onlyRenderVisibleElements
      nodesConnectable={false}
      deleteKeyCode={null}
      zoomOnDoubleClick={false}
    >
      <EdgeMarkers />
      <Background variant={BackgroundVariant.Dots} gap={24} size={1} color="#1f1f23" />
      <Legend tableCount={graph.cards.length} relationshipCount={graph.links.length} />
      <CanvasToolbar onReset={onReset} />
      <MiniMap pannable zoomable nodeColor={minimapColor} nodeBorderRadius={2} maskColor="rgba(0, 0, 0, 0.7)" ariaLabel="Minimap" />
    </ReactFlow>
  )
}
