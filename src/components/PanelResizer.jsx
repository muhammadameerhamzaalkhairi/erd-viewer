/** Drag handle (or arrow keys) to change a side panel's width. */
export default function PanelResizer({ side, width, min, max, onChange, label }) {
  const clamp = (value) => Math.min(max, Math.max(min, value))
  // Dragging right widens a left panel and narrows a right one.
  const direction = side === 'left' ? 1 : -1

  const onPointerDown = (event) => {
    event.preventDefault()
    const handle = event.currentTarget
    const startX = event.clientX
    handle.setPointerCapture(event.pointerId)
    const move = (e) => onChange(clamp(width + (e.clientX - startX) * direction))
    const stop = () => {
      handle.removeEventListener('pointermove', move)
      handle.removeEventListener('lostpointercapture', stop)
    }
    handle.addEventListener('pointermove', move)
    handle.addEventListener('lostpointercapture', stop)
  }

  const onKeyDown = (event) => {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return
    event.preventDefault()
    onChange(clamp(width + (event.key === 'ArrowRight' ? 16 : -16) * direction))
  }

  return (
    <div
      className={`resizer is-${side}`}
      role="separator"
      aria-orientation="vertical"
      aria-label={label}
      aria-valuenow={width}
      aria-valuemin={min}
      aria-valuemax={max}
      tabIndex={0}
      onPointerDown={onPointerDown}
      onKeyDown={onKeyDown}
    />
  )
}
