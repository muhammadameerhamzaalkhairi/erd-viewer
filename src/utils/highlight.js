// What a card or line should look like for the current hover or selection.
// A clicked item stays in force, so hover only counts when nothing is locked.

export const activeItem = (state) => state.selection ?? state.hover

// In focus mode the neighbours are the point, so the focused table dims nothing.
const dims = (state, item) => item.dim && !(state.focus && item.kind === 'table' && item.id === state.focus.id)

export function roleOf(state, tableId) {
  const item = activeItem(state)
  if (!item) return null
  const role = item.roles[tableId]
  if (!role) return dims(state, item) ? 'dim' : null
  return role === 'selected' && !state.selection ? 'hovered' : role
}

/**
 * 'lit' | 'dim' | 'faint' | 'hidden' | null for one relationship line. Lit wins
 * over everything, so what is being pointed at is always fully visible.
 */
export function edgeTone(state, link) {
  if (state.hoveredEdge === link.id) return 'lit'
  const item = activeItem(state)
  // A table lights its own lines; anything else lights lines between its tables.
  const lit = item && (item.kind === 'table' ? link.parent === item.id || link.child === item.id : !!(item.roles[link.parent] && item.roles[link.child]))
  if (lit) return 'lit'
  // A focus view is small and was asked for, so it shows every line.
  const mode = state.focus ? 'all' : state.panels.edgeMode
  if (mode === 'hover' || (mode === 'smart' && link.hub)) return 'hidden'
  if (mode === 'smart' && link.cross) return 'faint'
  return item && dims(state, item) ? 'dim' : null
}
