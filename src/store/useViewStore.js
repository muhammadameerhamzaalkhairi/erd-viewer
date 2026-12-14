// View state the user controls: cards, hover, selection, focus and panels.
import { create } from 'zustand'
import { neighbourhood } from '../utils/graph.js'

// The version changes with the layout, so positions saved for an old one are ignored.
const storageKey = (fingerprint) => `erd:positions:v2:${fingerprint}`
const PANELS_KEY = 'erd:panels'
const DEFAULT_PANELS = { sidebarWidth: 264, sidebarOpen: true, detailWidth: 440, detailOpen: true, edgeMode: 'smart' }
// Stops the highlight flickering while the pointer crosses several cards.
const HOVER_DELAY = 80
let hoverTimer

function readPanels() {
  try {
    return { ...DEFAULT_PANELS, ...JSON.parse(localStorage.getItem(PANELS_KEY)) }
  } catch {
    return DEFAULT_PANELS
  }
}

function readPositions(fingerprint) {
  try {
    return JSON.parse(localStorage.getItem(storageKey(fingerprint))) ?? {}
  } catch {
    return {} // storage blocked or corrupted: fall back to the automatic layout
  }
}

function writePositions(fingerprint, positions) {
  try {
    localStorage.setItem(storageKey(fingerprint), JSON.stringify(positions))
  } catch {
    // Dragging still works for this visit.
  }
}

export const useViewStore = create((set, get) => ({
  fingerprint: null,
  links: [],
  expanded: {},
  dragged: {},
  // Catalog items: the one under the pointer, and the one locked by a click.
  hover: null,
  selection: null,
  // { id, depth, ids } while only one table's neighbourhood is shown.
  focus: null,
  hoveredEdge: null,
  setHoveredEdge: (hoveredEdge) => set({ hoveredEdge }),
  // Raised to ask for the layout to be computed again.
  layoutVersion: 0,
  // "API Flow" panel, and the endpoint it draws (kept while other things are picked).
  flowOpen: false,
  flowKey: null,
  setFlowOpen: (flowOpen) => set({ flowOpen }),
  searchOpen: false,
  setSearchOpen: (searchOpen) => set({ searchOpen }),
  panels: readPanels(),
  setHover: (item) => {
    clearTimeout(hoverTimer)
    hoverTimer = setTimeout(() => set({ hover: item }), HOVER_DELAY)
  },
  // A fresh object every time, so choosing the same item again re-centres it.
  select: (item, { pan = true, column } = {}) => {
    clearTimeout(hoverTimer)
    const { focus } = get()
    // Focus mode ends if the new choice involves a table it is hiding.
    const hidden = focus && item.focus.some((id) => !focus.ids.has(id))
    set((state) => ({
      hover: null,
      selection: { ...item, pan, column },
      ...(item.kind === 'endpoint' && { flowKey: item.key }),
      // A searched column may be among the ones a card keeps folded away.
      ...(column && { expanded: { ...state.expanded, [item.id]: true } }),
      ...(hidden && { focus: null }),
    }))
  },
  clearSelection: () => {
    clearTimeout(hoverTimer)
    set({ hover: null, selection: null })
  },
  setFocus: (id, depth, links) => set({ hover: null, focus: { id, depth, ids: neighbourhood(links, id, depth) } }),
  exitFocus: () => set({ focus: null }),
  setPanels: (changes) => {
    const panels = { ...get().panels, ...changes }
    try {
      localStorage.setItem(PANELS_KEY, JSON.stringify(panels))
    } catch {
      // Sizes are simply not remembered.
    }
    set({ panels })
  },
  init: (fingerprint, links) => set({ fingerprint, links, dragged: readPositions(fingerprint) }),
  toggleExpanded: (id) => set((state) => ({ expanded: { ...state.expanded, [id]: !state.expanded[id] } })),
  savePositions: (nodes) => {
    const dragged = { ...get().dragged }
    for (const node of nodes) dragged[node.id] = { x: node.position.x, y: node.position.y }
    writePositions(get().fingerprint, dragged)
    set({ dragged })
  },
  resetLayout: () => {
    writePositions(get().fingerprint, {})
    set((state) => ({ dragged: {}, expanded: {}, focus: null, layoutVersion: state.layoutVersion + 1 }))
  },
}))
