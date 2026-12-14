// React Flow edge objects, restyled for the edge mode and the current highlight.
import { useMemo } from 'react'
import { useShallow } from 'zustand/react/shallow'
import { useViewStore } from '../store/useViewStore.js'
import { edgeTone } from '../utils/highlight.js'

const makeEdge = (link, routes) => ({
  id: link.id,
  type: 'relation',
  source: link.parent,
  target: link.child,
  sourceHandle: link.parentColumn,
  targetHandle: link.childColumn,
  data: { link, route: routes[link.id] },
  focusable: false,
  selectable: false,
})

// One object per edge and style, so unchanged lines are not redrawn.
const cache = new WeakMap()

function styled(edge, tone, passive) {
  if (!tone) return edge
  const key = tone === 'lit' && passive ? 'passive' : tone
  if (!cache.has(edge)) cache.set(edge, {})
  return (cache.get(edge)[key] ??= {
    ...edge,
    hidden: tone === 'hidden',
    // Highlighted lines go above the other lines and the cards.
    zIndex: tone === 'lit' ? 1000 : 0,
    className: key === 'passive' ? 'edge-lit is-passive' : `edge-${tone}`,
  })
}

export function useEdges(view) {
  const base = useMemo(() => view.links.map((link) => makeEdge(link, view.routes)), [view])
  const tones = useViewStore(useShallow((state) => view.links.map((link) => edgeTone(state, link))))
  // While only hovering, a line on top of a card must not steal the pointer from it.
  const passive = useViewStore((state) => !state.selection && !!state.hover)
  return useMemo(() => base.map((edge, i) => styled(edge, tones[i], passive)), [base, tones, passive])
}
