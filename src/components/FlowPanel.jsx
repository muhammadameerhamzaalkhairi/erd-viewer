// "API Flow": the selected endpoint as a diagram under the ERD canvas.
import { useMemo, useState } from 'react'
import { X } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import { flowLayout } from '../utils/flowLayout.js'
import VerbBadge from './VerbBadge.jsx'

const LAYERS = { controller: 'Controller', service: 'Service', repository: 'Repository', helper: 'Helper', data: 'Database' }
const PADDING = 16

function path(from, to) {
  const x1 = from.x + from.width
  const y1 = from.y + from.height / 2
  const x2 = to.x
  const y2 = to.y + to.height / 2
  // Method to method is a tree connector: across, down, across.
  if (to.kind === 'method') return `M${x1} ${y1}H${x2 - 16}V${y2}H${x2}`
  // Bend just before the target, so long lines stay level on their own row.
  const bend = Math.max(x1, x2 - 40)
  return `M${x1} ${y1}H${bend}C${bend + 20} ${y1} ${x2 - 20} ${y2} ${x2} ${y2}`
}

function edgeClass(edge, active) {
  const on = active && (edge.from === active || edge.to === active)
  return [edge.write && 'is-write', on && 'is-on', active && !on && 'is-off'].filter(Boolean).join(' ') || undefined
}

function Node({ node, endpoint, catalog, onActive }) {
  const select = useViewStore((state) => state.select)
  // Pointing at a box, or tabbing to it, picks out its own lines.
  const box = {
    style: { left: node.x, top: node.y, width: node.width, height: node.height },
    onMouseEnter: () => onActive(node.key),
    onMouseLeave: () => onActive(null),
    onFocus: () => onActive(node.key),
    onBlur: () => onActive(null),
  }

  if (node.kind === 'table') {
    const item = catalog.table(node.id)
    const access = node.write ? (node.read ? 'read, write' : 'write') : 'read'
    return (
      <button type="button" {...box} className={`flow-node flow-table${node.write ? ' is-write' : ''}`} onClick={() => item && select(item)} title={`${node.id}: ${access}`}>
        <strong>{item?.label ?? node.id}</strong>
        <span>{access}</span>
      </button>
    )
  }
  if (node.kind === 'procedure') {
    const item = catalog.byId.get(`procedure:${node.id}`)
    const names = (ids) => ids.map((id) => catalog.table(id)?.label ?? id).join(', ')
    let effect = 'stored procedure'
    if (node.writes.length) effect = `writes ${names(node.writes)}`
    else if (node.reads.length) effect = `reads ${names(node.reads)}`
    return (
      <button type="button" {...box} className="flow-node flow-procedure" onClick={() => item && select(item)} title={`${node.id}\n${effect}`}>
        <strong>{item?.label ?? node.id}</strong>
        <span>{effect}</span>
      </button>
    )
  }
  const { method } = node
  const name = `${method.class}.${method.method}`
  if (node.kind === 'endpoint') {
    return (
      <button type="button" {...box} className="flow-node" onClick={() => select(endpoint)} title={`${endpoint.object.route ?? endpoint.label}\n${name}`}>
        <strong>
          {endpoint.verb && <VerbBadge verb={endpoint.verb} />} {endpoint.route ?? endpoint.label}
        </strong>
        <span>{name}</span>
      </button>
    )
  }
  return (
    <div {...box} className="flow-node" title={`${name}\n${method.file}:${method.line}`}>
      <strong>{method.method}</strong>
      <span>
        {LAYERS[method.layer]} · {method.class}
      </span>
    </div>
  )
}

export default function FlowPanel({ catalog }) {
  const key = useViewStore((state) => state.flowKey)
  const setFlowOpen = useViewStore((state) => state.setFlowOpen)
  const endpoint = key ? catalog.byId.get(key) : null
  const layout = useMemo(() => endpoint && flowLayout(endpoint.object.chain, catalog.apis.methods), [endpoint, catalog])
  const [active, setActive] = useState(null)
  const byKey = new Map(layout?.nodes.map((node) => [node.key, node]))

  return (
    <section className="flow" aria-label="API flow">
      <div className="panel-header">
        <span className="panel-title">
          API Flow{endpoint && <span className="flow-title">{endpoint.label}</span>}
        </span>
        <button type="button" className="icon-button" onClick={() => setFlowOpen(false)} aria-label="Close API Flow" title="Close API Flow">
          <X size={14} strokeWidth={1.75} aria-hidden="true" />
        </button>
      </div>
      <div className="flow-body" tabIndex={0}>
        {!layout ? (
          <p className="flow-empty">Pick an endpoint under APIs in the explorer to see its flow.</p>
        ) : (
          <div className="flow-canvas" style={{ width: layout.width, height: layout.height, margin: PADDING }}>
            <svg width={layout.width} height={layout.height} aria-hidden="true">
              {layout.edges.map((edge) => (
                <path key={`${edge.from}>${edge.to}`} d={path(byKey.get(edge.from), byKey.get(edge.to))} className={edgeClass(edge, active)} />
              ))}
            </svg>
            {layout.nodes.map((node) => (
              <Node key={node.key} node={node} endpoint={endpoint} catalog={catalog} onActive={setActive} />
            ))}
          </div>
        )}
      </div>
    </section>
  )
}
