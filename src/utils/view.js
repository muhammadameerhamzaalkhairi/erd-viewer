import { useCallback } from 'react'
import { useReactFlow } from '@xyflow/react'

export const MIN_ZOOM = 0.08
export const MAX_ZOOM = 2.5
const PADDING = 0.04

/**
 * Fits every table on screen. The bounds come from the card sizes we already
 * know, because cards that are off screen are not mounted and so not measured.
 */
export function useFitAll() {
  const { getNodes, fitBounds } = useReactFlow()
  return useCallback(() => {
    const nodes = getNodes()
    if (!nodes.length) return
    const left = Math.min(...nodes.map((n) => n.position.x))
    const top = Math.min(...nodes.map((n) => n.position.y))
    const right = Math.max(...nodes.map((n) => n.position.x + n.width))
    const bottom = Math.max(...nodes.map((n) => n.position.y + n.height))
    fitBounds({ x: left, y: top, width: right - left, height: bottom - top }, { padding: PADDING })
  }, [getNodes, fitBounds])
}
