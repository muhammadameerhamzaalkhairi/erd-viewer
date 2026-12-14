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

export function toneOf(state, parent, child) {
  const item = activeItem(state)
  if (!item) return null
  // A table lights its own lines; a routine lights lines between tables it uses.
  const lit = item.kind === 'table' ? parent === item.id || child === item.id : !!(item.roles[parent] && item.roles[child])
  if (lit) return 'edge-lit'
  return dims(state, item) ? 'edge-dim' : null
}
