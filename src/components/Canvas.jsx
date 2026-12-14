import { useCallback, useEffect, useRef } from 'react'
import { Background, BackgroundVariant, MiniMap, Position, ReactFlow, useNodesState } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { cardHeight, rowCenter } from '../utils/graph.js'
import { activeItem } from '../utils/highlight.js'
import { isTyping } from '../utils/keyboard.js'
import { placeCards, placeModules } from '../utils/positions.js'
import { MAX_ZOOM, MIN_ZOOM, useFitAll, useStartView } from '../utils/view.js'
import ClusterBoxes from './ClusterBoxes.jsx'
import ApiUsageHint from './ApiUsageHint.jsx'
import CanvasToolbar from './CanvasToolbar.jsx'
import EdgeMarkers from './EdgeMarkers.jsx'
import FocusBar from './FocusBar.jsx'
import Legend from './Legend.jsx'
import RelationEdge from './RelationEdge.jsx'
import TableNode from './TableNode.jsx'
import { useCamera, useCanvasView } from './useCanvasView.js'
import { useEdges } from './useEdges.js'

// Defined outside the component so React Flow does not re-register them.
const nodeTypes = { table: TableNode }
const edgeTypes = { relation: RelationEdge }

// Static anchors let lines be drawn to cards that are off screen and not mounted.
function handlesOf(card, expanded) {
  const handles = []
  const anchor = (type, column) => {
    const source = type === 'source'
    handles.push({
      id: column,
      type,
      position: source ? Position.Right : Position.Left,
      x: source ? card.width - 1 : 0,
      y: rowCenter(card, column, expanded),
      width: 1,
      height: 1,
    })
  }
  for (const column of card.columns) {
    if (column.primaryKey || card.referenced.includes(column.name)) anchor('source', column.name)
    if (column.foreignKey) anchor('target', column.name)
  }
  return handles
}

function makeNode(card, position, home, expanded) {
  return {
    id: card.id,
    type: 'table',
    position,
    width: card.width,
    height: cardHeight(card, expanded),
    // An expanded card must cover any line that runs behind it.
    zIndex: expanded ? 1 : 0,
    data: { card, expanded, home },
    handles: handlesOf(card, expanded),
    ariaLabel: `Table ${card.name}`,
  }
}

export default function Canvas({ graph, layout, catalog }) {
  const container = useRef(null)
  const { view, isFocusView } = useCanvasView(graph, layout)
  const [nodes, setNodes, onNodesChange] = useNodesState([])
  const edges = useEdges(view)
  const setHoveredEdge = useViewStore((state) => state.setHoveredEdge)
  const expanded = useViewStore((state) => state.expanded)
  const dragged = useViewStore((state) => state.dragged)
  const savePositions = useViewStore((state) => state.savePositions)
  const resetLayout = useViewStore((state) => state.resetLayout)
  const select = useViewStore((state) => state.select)
  const setHover = useViewStore((state) => state.setHover)
  const clearSelection = useViewStore((state) => state.clearSelection)
  const item = useViewStore(activeItem)
  const fitAll = useFitAll()
  const startView = useStartView(graph.clusters, container)
  const isDragging = useRef(false)

  // Only cards whose position or size changed get a new object, so the rest do not re-render.
  useEffect(() => {
    // Saved positions and module frames belong to the full diagram, not to a focus view.
    const placed = isFocusView
      ? placeCards(view.cards, view.positions, {}, expanded)
      : placeModules(view.cards, view.positions, dragged, expanded, graph.clusters)
    setNodes((current) => {
      const previous = new Map(current.map((node) => [node.id, node]))
      return view.cards.map((card) => {
        const node = previous.get(card.id)
        const position = placed[card.id]
        const home = view.positions[card.id]
        const isExpanded = !!expanded[card.id]
        const same = node && node.data.home === home && node.data.expanded === isExpanded
        if (same && node.position.x === position.x && node.position.y === position.y) return node
        return makeNode(card, position, home, isExpanded)
      })
    })
  }, [view, isFocusView, dragged, expanded, graph, setNodes])

  const onNodeClick = useCallback((_event, node) => select(catalog.table(node.id), { pan: false }), [catalog, select])
  const onNodeMouseEnter = useCallback(
    (_event, node) => !isDragging.current && setHover(catalog.table(node.id)),
    [catalog, setHover],
  )
  const onNodeMouseLeave = useCallback(() => setHover(null), [setHover])
  const onNodeDragStart = useCallback(() => {
    isDragging.current = true
    setHover(null)
  }, [setHover])
  const onNodeDragStop = useCallback(
    (_event, _node, moved) => {
      isDragging.current = false
      if (!isFocusView) savePositions(moved)
    },
    [isFocusView, savePositions],
  )
  // Enter on a card reached with the keyboard does what a click does.
  const onKeyDown = useCallback(
    (event) => {
      const id = event.key === 'Enter' && event.target.classList.contains('react-flow__node') && event.target.dataset.id
      if (id) select(catalog.table(id), { pan: false })
    },
    [catalog, select],
  )
  const onEdgeMouseEnter = useCallback((_event, edge) => setHoveredEdge(edge.id), [setHoveredEdge])
  const onEdgeMouseLeave = useCallback(() => setHoveredEdge(null), [setHoveredEdge])

  const ready = nodes.length === view.cards.length && nodes.every((node) => node.data.home === view.positions[node.id])
  useCamera({ view, isFocusView, ready, container, startView })

  useEffect(() => {
    const onKey = (event) => {
      if (event.key.toLowerCase() !== 'f' || event.ctrlKey || event.metaKey || event.altKey || isTyping(event)) return
      fitAll()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [fitAll])

  const roles = item?.roles
  const minimapColor = useCallback((node) => (roles?.[node.id] ? 'var(--accent)' : '#71717a'), [roles])

  if (!nodes.length) return null

  return (
    <ReactFlow
      ref={container}
      // Fading hundreds of items at once drops frames, so big diagrams switch instantly.
      className={graph.cards.length > 100 ? 'is-large' : undefined}
      nodes={nodes}
      edges={edges}
      nodeTypes={nodeTypes}
      edgeTypes={edgeTypes}
      onNodesChange={onNodesChange}
      onNodeClick={onNodeClick}
      onNodeMouseEnter={onNodeMouseEnter}
      onNodeMouseLeave={onNodeMouseLeave}
      onNodeDragStart={onNodeDragStart}
      onNodeDragStop={onNodeDragStop}
      onPaneClick={clearSelection}
      onEdgeMouseEnter={onEdgeMouseEnter}
      onEdgeMouseLeave={onEdgeMouseLeave}
      onKeyDown={onKeyDown}
      onInit={() => requestAnimationFrame(startView)}
      attributionPosition="bottom-left"
      forceColorMode="dark"
      minZoom={MIN_ZOOM}
      maxZoom={MAX_ZOOM}
      onlyRenderVisibleElements
      nodesConnectable={false}
      deleteKeyCode={null}
      zoomOnDoubleClick={false}
    >
      <EdgeMarkers />
      {!isFocusView && <ClusterBoxes clusters={graph.clusters} nodes={nodes} />}
      <Background variant={BackgroundVariant.Dots} gap={24} size={1} color="#1f1f23" />
      <Legend tableCount={graph.cards.length} relationshipCount={graph.links.length} />
      <CanvasToolbar onReset={resetLayout} hasApis={!!catalog.apis} />
      <ApiUsageHint catalog={catalog} />
      <FocusBar catalog={catalog} />
      <MiniMap pannable zoomable nodeColor={minimapColor} nodeBorderRadius={2} maskColor="rgba(0, 0, 0, 0.7)" ariaLabel="Minimap" />
    </ReactFlow>
  )
}
