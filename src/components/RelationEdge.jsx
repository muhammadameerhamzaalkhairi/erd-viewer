import { memo } from 'react'
import { BaseEdge, useInternalNode } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { directPath, roundedPath } from '../utils/edgePath.js'

const isAt = (node, point) => Math.abs(node.position.x - point.x) < 0.5 && Math.abs(node.position.y - point.y) < 0.5

/** A line stays lit only if the selection touches both of its tables. */
const toneOf = (selection, source, target) => {
  if (!selection?.dim) return null
  return selection.roles[source] && selection.roles[target] ? 'edge-lit' : 'edge-dim'
}

/** source = referenced table ("1" end), target = table with the foreign key. */
function RelationEdge({ id, source, target, data }) {
  const parent = useInternalNode(source)
  const child = useInternalNode(target)
  const tone = useViewStore((state) => toneOf(state.selection, source, target))
  if (!parent || !child) return null

  const { link, route } = data
  // The routed line is valid only while both cards are where the layout put them,
  // and only for the collapsed row positions it was computed with.
  const routed =
    route && isAt(parent, parent.data.home) && isAt(child, child.data.home) && !parent.data.expanded && !child.data.expanded
  const path = routed ? roundedPath(route) : directPath(link, parent, child)

  return (
    <BaseEdge
      id={id}
      path={path}
      className={tone ? `react-flow__edge-path ${tone}` : undefined}
      markerStart="url(#erd-one)"
      markerEnd={link.oneToOne ? 'url(#erd-one)' : 'url(#erd-many)'}
      interactionWidth={0}
    />
  )
}

export default memo(RelationEdge)
