import { useCallback } from 'react'
import { useReactFlow } from '@xyflow/react'
import { CORE } from './cluster.js'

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

// Below this the diagram is a wall of tiny boxes, so the page opens closer in.
const START_ZOOM = 0.35

/**
 * The opening view: everything if that stays legible, otherwise the core and the
 * largest module. The Fit button still shows everything.
 */
export function useStartView(clusters, container) {
  const { getNodes, setCenter } = useReactFlow()
  const fitAll = useFitAll()
  return useCallback(() => {
    const nodes = getNodes()
    if (!nodes.length) return
    const { clientWidth, clientHeight } = container.current
    const zoomFor = (bounds) => Math.min(clientWidth / bounds.width, clientHeight / bounds.height) * (1 - PADDING)
    if (zoomFor(boundsOf(nodes)) >= START_ZOOM) return fitAll()

    const largest = [...clusters].filter((c) => c.id !== CORE).sort((a, b) => b.tables.length - a.tables.length)[0]
    const wanted = new Set([...(clusters.find((c) => c.id === CORE)?.tables ?? []), ...(largest?.tables ?? [])])
    const bounds = boundsOf(nodes.filter((node) => wanted.has(node.id)))
    const zoom = Math.min(1, Math.max(START_ZOOM, zoomFor(bounds)))
    setCenter(bounds.x + bounds.width / 2, bounds.y + bounds.height / 2, { zoom })
  }, [clusters, container, getNodes, setCenter, fitAll])
}
