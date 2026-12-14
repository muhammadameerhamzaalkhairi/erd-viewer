import { useCallback } from 'react'
import { useReactFlow } from '@xyflow/react'

export const MIN_ZOOM = 0.08
export const MAX_ZOOM = 2.5
const PADDING = 0.04

const boundsOf = (nodes) => {
  const x = Math.min(...nodes.map((n) => n.position.x))
  const y = Math.min(...nodes.map((n) => n.position.y))
  return {
    x,
    y,
    width: Math.max(...nodes.map((n) => n.position.x + n.width)) - x,
    height: Math.max(...nodes.map((n) => n.position.y + n.height)) - y,
  }
}

/** Centres the given tables, zooming out as far as needed but never past 100%. */
export function useFocusTables() {
  const { getNodes, setCenter } = useReactFlow()
  return useCallback(
    (ids, viewWidth, viewHeight) => {
      const nodes = getNodes().filter((node) => ids.includes(node.id))
      if (!nodes.length) return
      const { x, y, width, height } = boundsOf(nodes)
      const zoom = Math.max(MIN_ZOOM, Math.min(1, (viewWidth * 0.8) / width, (viewHeight * 0.8) / height))
      setCenter(x + width / 2, y + height / 2, { zoom })
    },
    [getNodes, setCenter],
  )
}

/**
 * Fits every table on screen. The bounds come from the card sizes we already
 * know, because cards that are off screen are not mounted and so not measured.
 */
export function useFitAll() {
  const { getNodes, fitBounds } = useReactFlow()
  return useCallback(() => {
    const nodes = getNodes()
    if (!nodes.length) return
    fitBounds(boundsOf(nodes), { padding: PADDING })
  }, [getNodes, fitBounds])
}
