// View state the user controls: cards, selection and panel sizes.
import { create } from 'zustand'

const storageKey = (fingerprint) => `erd:positions:${fingerprint}`
const PANELS_KEY = 'erd:panels'
const DEFAULT_PANELS = { sidebarWidth: 264, sidebarOpen: true, detailWidth: 440 }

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
  expanded: {},
  dragged: {},
  // The catalog item picked in the sidebar, or null.
  selection: null,
  panels: readPanels(),
  // A fresh object every time, so choosing the same item again re-centres it.
  select: (item) => set({ selection: { ...item } }),
  clearSelection: () => set({ selection: null }),
  setPanels: (changes) => {
    const panels = { ...get().panels, ...changes }
    try {
      localStorage.setItem(PANELS_KEY, JSON.stringify(panels))
    } catch {
      // Sizes are simply not remembered.
    }
    set({ panels })
  },
  init: (fingerprint) => set({ fingerprint, dragged: readPositions(fingerprint) }),
  toggleExpanded: (id) => set((state) => ({ expanded: { ...state.expanded, [id]: !state.expanded[id] } })),
  savePositions: (nodes) => {
    const dragged = { ...get().dragged }
    for (const node of nodes) dragged[node.id] = { x: node.position.x, y: node.position.y }
    writePositions(get().fingerprint, dragged)
    set({ dragged })
  },
  resetLayout: () => {
    writePositions(get().fingerprint, {})
    set({ dragged: {}, expanded: {} })
  },
}))
