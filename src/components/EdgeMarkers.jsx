// Crow's-foot notation. context-stroke makes a marker follow its line's colour.
const MARKER = {
  viewBox: '0 0 12 12',
  markerWidth: 12,
  markerHeight: 12,
  refX: 12,
  refY: 6,
  orient: 'auto-start-reverse',
  markerUnits: 'userSpaceOnUse',
}

export const ONE_PATH = 'M5 1.5V10.5'
export const MANY_PATH = 'M2 6L12 1.5M2 6L12 10.5'

export default function EdgeMarkers() {
  return (
    <svg className="edge-markers" aria-hidden="true">
      <defs>
        <marker id="erd-one" {...MARKER}>
          <path d={ONE_PATH} fill="none" stroke="context-stroke" />
        </marker>
        <marker id="erd-many" {...MARKER}>
          <path d={MANY_PATH} fill="none" stroke="context-stroke" />
        </marker>
      </defs>
    </svg>
  )
}
