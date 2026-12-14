// What is on the canvas (all tables, or one neighbourhood with its own compact
// layout) and where the camera looks.
import { useEffect, useMemo, useRef, useState } from 'react'
import { useReactFlow } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { getElk } from '../utils/elkClient.js'
import { computeLayout } from '../utils/layout.js'
import { useFocusTables } from '../utils/view.js'

export function useCanvasView(graph, layout) {
  const full = useMemo(() => ({ cards: graph.cards, links: graph.links, ...layout }), [graph, layout])
  const focus = useViewStore((state) => state.focus)
  const [focused, setFocused] = useState(null)
  // Forget the old neighbourhood, so the next focus does not flash it.
  if (!focus && focused) setFocused(null)

  useEffect(() => {
    if (!focus) return
    let cancelled = false
    const cards = graph.cards.filter((card) => focus.ids.has(card.id))
    const links = graph.links.filter((link) => focus.ids.has(link.parent) && focus.ids.has(link.child))
    computeLayout(getElk(), cards, links)
      .then((result) => !cancelled && setFocused({ cards, links, ...result }))
      .catch((error) => {
        // Better the full diagram than a focus view that never arrives.
        console.error(error)
        useViewStore.getState().exitFocus()
      })
    return () => {
      cancelled = true
    }
  }, [focus, graph])

  const view = focus && focused ? focused : full
  return { view, isFocusView: view !== full }
}

/** Lets React Flow take in a new canvas width before we move. */
function afterTwoFrames(callback) {
  let frame = requestAnimationFrame(() => {
    frame = requestAnimationFrame(callback)
  })
  return () => cancelAnimationFrame(frame)
}

/**
 * Moves the camera after a focus view appears or goes, or an item is picked.
 * `ready` means the canvas already holds the cards of `view`.
 */
export function useCamera({ view, isFocusView, ready, container, startView }) {
  const selection = useViewStore((state) => state.selection)
  const focusTables = useFocusTables()
  const { getNode, getViewport, setViewport, setCenter } = useReactFlow()
  const seen = useRef({ view: null, isFocusView: false, selection: null })
  // Where the user was looking before focus mode, to go back there.
  const before = useRef(null)

  useEffect(() => {
    if (!ready) return
    // The first view is framed by the canvas itself.
    seen.current.view ??= view

    return afterTwoFrames(() => {
      const last = seen.current
      seen.current = { view, isFocusView, selection }
      const { clientWidth, clientHeight } = container.current
      // An endpoint has no tables to move to until it is highlighted on the canvas.
      const look = (ids) => ids.length && focusTables(ids, clientWidth, clientHeight)

      if (view !== last.view) {
        if (isFocusView) {
          if (!last.isFocusView) before.current = getViewport()
          look(view.cards.map((card) => card.id))
        } else if (selection) look(selection.focus)
        // A recomputed layout is framed like a fresh page.
        else if (!last.isFocusView) startView()
        else if (before.current) setViewport(before.current)
        return
      }

      if (!selection || selection === last.selection) return
      if (selection.pan) return look(selection.focus)
      // A card clicked on the canvas stays put unless the detail panel covered it.
      const node = getNode(selection.id)
      if (!node) return
      const { x, y, zoom } = getViewport()
      const left = node.position.x * zoom + x
      const top = node.position.y * zoom + y
      if (left > clientWidth - 40 || left + node.width * zoom < 40 || top > clientHeight - 40 || top + node.height * zoom < 40) {
        setCenter(node.position.x + node.width / 2, node.position.y + node.height / 2, { zoom })
      }
    })
  }, [ready, view, isFocusView, selection, container, focusTables, getNode, getViewport, setViewport, setCenter, startView])
}
