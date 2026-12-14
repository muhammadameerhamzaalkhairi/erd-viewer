// The "APIs" folder: controllers, then their endpoints.
import { memo, useEffect, useRef, useState } from 'react'
import { ChevronRight, Cog } from 'lucide-react'
import { filterGroups } from '../data/apiCatalog.js'
import VerbBadge from './VerbBadge.jsx'

const icon = { size: 14, strokeWidth: 1.75, 'aria-hidden': true }

const Endpoint = memo(function Endpoint({ item, selected, onSelect, onHover }) {
  const ref = useRef(null)
  useEffect(() => {
    if (selected) ref.current.scrollIntoView({ block: 'nearest' })
  }, [selected])
  const title = item.verb ? `${item.verb} ${item.object.route}` : item.label

  return (
    <li>
      <button ref={ref} type="button" className="tree-row tree-item tree-endpoint" aria-current={selected || undefined} title={title}
        onClick={() => onSelect(item)}
        onMouseEnter={() => onHover(item)}
        onMouseLeave={() => onHover(null)}
        onFocus={() => onHover(item)}
        onBlur={() => onHover(null)}
      >
        {item.verb ? <VerbBadge verb={item.verb} /> : <Cog {...icon} />}
        {/* Cut at the start when too long: the end of a route is what differs. */}
        <span className="route">
          <bdi>{item.route ?? item.label}</bdi>
        </span>
      </button>
    </li>
  )
})

/** apis is null when there is no usable api.json; problem then says why. */
export default function ApiTree({ apis, problem, query, selection, onSelect, onHover }) {
  const [open, setOpen] = useState(false)
  const [openGroups, setOpenGroups] = useState({})
  const searching = query.trim() !== ''
  const groups = apis ? filterGroups(apis.groups, query) : []
  const found = groups.reduce((n, g) => n + g.items.filter((i) => !i.object.background).length, 0)
  const expanded = searching ? groups.length > 0 : open

  // Show an endpoint that was chosen elsewhere.
  const [shown, setShown] = useState(null)
  if (selection !== shown) {
    setShown(selection)
    const group = selection?.kind === 'endpoint' && apis?.groups.find((g) => g.items.some((i) => i.key === selection.key))
    if (group) {
      setOpen(true)
      setOpenGroups({ ...openGroups, [group.key]: true })
    }
  }

  return (
    <section>
      <button type="button" className="tree-row tree-folder" aria-expanded={expanded} onClick={() => setOpen(!expanded)}>
        <ChevronRight {...icon} className="chevron" />
        <span>APIs</span>
        {apis && <span className="count">{searching ? `${found} of ${apis.count}` : apis.count}</span>}
      </button>
      {expanded && !apis && <p className="tree-empty">{problem}</p>}
      {expanded && (
        <ul>
          {groups.map((group) => {
            const groupOpen = searching || !!openGroups[group.key]
            return (
              <li key={group.key}>
                <button type="button" className="tree-row tree-group" aria-expanded={groupOpen} onClick={() => setOpenGroups((current) => ({ ...current, [group.key]: !groupOpen }))}>
                  <ChevronRight {...icon} className="chevron" />
                  <span>{group.title}</span>
                  <span className="count">{group.items.length}</span>
                </button>
                {groupOpen && (
                  <ul>
                    {group.items.map((item) => (
                      <Endpoint key={item.key} item={item} selected={selection?.key === item.key} onSelect={onSelect} onHover={onHover} />
                    ))}
                  </ul>
                )}
              </li>
            )
          })}
        </ul>
      )}
    </section>
  )
}
