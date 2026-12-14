// View state the user controls: expanded cards and dragged positions.
import { create } from 'zustand'

const storageKey = (fingerprint) => `erd:positions:${fingerprint}`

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
