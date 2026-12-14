import { memo } from 'react'
import { BaseEdge, EdgeLabelRenderer, useInternalNode } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { directPoints, roundedPath } from '../utils/edgePath.js'

const isAt = (node, point) => Math.abs(node.position.x - point.x) < 0.5 && Math.abs(node.position.y - point.y) < 0.5

/** The middle of the longest piece, where a label has the most room. */
function labelPoint(points) {
  let best = null
  for (let i = 1; i < points.length; i++) {
    const [a, b] = [points[i - 1], points[i]]
    const length = Math.abs(a.x - b.x) + Math.abs(a.y - b.y)
    if (!best || length > best.length) best = { length, x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }
  }
  return best
}

const columnsOf = (name, columns) => `${name}.${columns.join(', ')}`

/** source = referenced table ("1" end), target = table with the foreign key. */
function RelationEdge({ id, source, target, data }) {
  const parent = useInternalNode(source)
  const child = useInternalNode(target)
  const hovered = useViewStore((state) => state.hoveredEdge === id)
  if (!parent || !child) return null

  const { link, route } = data
  // The routed line is valid only while both cards are where the layout put them,
  // and only for the collapsed row positions it was computed with.
  const routed =
    route && isAt(parent, parent.data.home) && isAt(child, child.data.home) && !parent.data.expanded && !child.data.expanded
  const points = routed ? route : directPoints(link, parent, child)
  const label = hovered && labelPoint(points)

  return (
    <>
      <BaseEdge
        id={id}
        path={roundedPath(points)}
        markerStart="url(#erd-one)"
        markerEnd={link.oneToOne ? 'url(#erd-one)' : 'url(#erd-many)'}
        interactionWidth={12}
      />
      {label && (
        <EdgeLabelRenderer>
          <div className="edge-label" style={{ transform: `translate(-50%, -50%) translate(${label.x}px, ${label.y}px)` }}>
            {columnsOf(child.data.card.name, link.childColumns)} → {columnsOf(parent.data.card.name, link.parentColumns)}
          </div>
        </EdgeLabelRenderer>
      )}
    </>
  )
}

export default memo(RelationEdge)
