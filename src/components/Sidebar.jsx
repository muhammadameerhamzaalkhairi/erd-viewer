import { Fragment, memo, useEffect, useMemo, useRef, useState } from 'react'
import { Boxes, ChevronRight, Eye, PanelLeftClose, PanelLeftOpen, Search, SquareFunction, SquareTerminal, Table2, X, Zap } from 'lucide-react'
import { filterGroups } from '../data/apiCatalog.js'
import { filterFolders } from '../data/catalog.js'
import { useViewStore } from '../store/useViewStore.js'
import { activeItem } from '../utils/highlight.js'
import ApiTree from './ApiTree.jsx'
import PanelResizer from './PanelResizer.jsx'

const ICONS = { cluster: Boxes, table: Table2, view: Eye, procedure: SquareTerminal, function: SquareFunction, trigger: Zap }
const icon = { size: 14, strokeWidth: 1.75, 'aria-hidden': true }

// Memoised so that choosing one item does not redraw the other 180.
const Item = memo(function Item({ item, selected, used, onSelect, onHover }) {
  const ref = useRef(null)
  const Icon = ICONS[item.kind]
  // An item can be chosen from the detail panel, so bring it into view.
  useEffect(() => {
    if (selected) ref.current.scrollIntoView({ block: 'nearest' })
  }, [selected])

  return (
    <li>
      <button ref={ref} type="button" className={used ? 'tree-row tree-item is-used' : 'tree-row tree-item'} aria-current={selected || undefined} title={item.label}
        onClick={() => onSelect(item)}
        onMouseEnter={() => onHover(item)}
        onMouseLeave={() => onHover(null)}
        onFocus={() => onHover(item)}
        onBlur={() => onHover(null)}
      >
        <Icon {...icon} />
        <span>{item.label}</span>
        {used && <span className="used-mark">called</span>}
      </button>
    </li>
  )
})

/** Up and down move between rows; left and right close and open a folder. */
function onTreeKeyDown(event) {
  const row = event.target.closest('.tree-row')
  if (!row) return
  if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
    const rows = [...event.currentTarget.querySelectorAll('.tree-row')]
    rows[rows.indexOf(row) + (event.key === 'ArrowDown' ? 1 : -1)]?.focus()
    event.preventDefault()
  } else if (row.ariaExpanded && (event.key === 'ArrowLeft') === (row.ariaExpanded === 'true') && event.key.startsWith('Arrow')) {
    row.click()
    event.preventDefault()
  }
}

export default function Sidebar({ catalog }) {
  const [query, setQuery] = useState('')
  const [open, setOpen] = useState({ cluster: true, table: true })
  const selection = useViewStore((state) => state.selection)
  const select = useViewStore((state) => state.select)
  const setHover = useViewStore((state) => state.setHover)
  const panels = useViewStore((state) => state.panels)
  const setPanels = useViewStore((state) => state.setPanels)
  // Procedures called by the endpoint being pointed at or picked.
  const calls = useViewStore((state) => {
    const item = activeItem(state)
    return item?.kind === 'endpoint' ? item.object.procedures : null
  })
  const used = useMemo(() => new Set(calls?.map((id) => `procedure:${id}`)), [calls])
  const searching = query.trim() !== ''
  const folders = filterFolders(catalog.folders, query)
  const noEndpoints = !catalog.apis || !filterGroups(catalog.apis.groups, query).length
  // The APIs folder sits right after Modules.
  const apiAt = catalog.folders[0]?.kind === 'cluster' ? 1 : 0
  const apiTree = <ApiTree apis={catalog.apis} problem={catalog.apiProblem} query={query} selection={selection} onSelect={select} onHover={setHover} />

  // Show the folder of an item that was chosen elsewhere.
  const [shownSelection, setShownSelection] = useState(null)
  if (selection !== shownSelection) {
    setShownSelection(selection)
    if (selection && selection.kind !== 'endpoint' && !open[selection.kind]) setOpen({ ...open, [selection.kind]: true })
  }

  if (!panels.sidebarOpen) {
    return (
      <nav className="sidebar-rail" aria-label="Explorer">
        <button type="button" className="icon-button" onClick={() => setPanels({ sidebarOpen: true })} aria-label="Show explorer" title="Show explorer">
          <PanelLeftOpen {...icon} />
        </button>
      </nav>
    )
  }

  return (
    <nav className="sidebar" style={{ width: panels.sidebarWidth }} aria-label="Explorer">
      <div className="panel-header">
        <span className="panel-title">Explorer</span>
        <button type="button" className="icon-button" onClick={() => setPanels({ sidebarOpen: false })} aria-label="Hide explorer" title="Hide explorer">
          <PanelLeftClose {...icon} />
        </button>
      </div>

      <div className="search">
        <Search {...icon} />
        <input
          type="text"
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          onKeyDown={(event) => {
            // Esc clears the text first; a second Esc clears the selection.
            if (event.key === 'Escape' && query) {
              event.stopPropagation()
              setQuery('')
            }
          }}
          placeholder="Filter by name"
          aria-label="Filter by name"
          spellCheck={false}
        />
        {query && (
          <button type="button" className="icon-button" onClick={() => setQuery('')} aria-label="Clear filter" title="Clear filter">
            <X {...icon} />
          </button>
        )}
      </div>

      <div className="tree" onKeyDown={onTreeKeyDown}>
        {folders.map((folder, index) => {
          const total = catalog.folders[index].items.length
          const expanded = searching ? folder.items.length > 0 : !!open[folder.kind]
          return (
            <Fragment key={folder.kind}>
              {index === apiAt && apiTree}
              <section>
                <button type="button" className="tree-row tree-folder" aria-expanded={expanded} onClick={() => setOpen({ ...open, [folder.kind]: !expanded })}>
                  <ChevronRight {...icon} className="chevron" />
                  <span>{folder.title}</span>
                  {folder.kind === 'procedure' && used.size > 0 && <span className="used-mark">{used.size} called</span>}
                  <span className="count">{searching ? `${folder.items.length} of ${total}` : total}</span>
                </button>
                {expanded && (
                  <ul>
                    {!folder.items.length && <li className="tree-empty">None in this database</li>}
                    {folder.items.map((item) => (
                      <Item key={item.key} item={item} selected={selection?.key === item.key} used={used.has(item.key)} onSelect={select} onHover={setHover} />
                    ))}
                  </ul>
                )}
              </section>
            </Fragment>
          )
        })}
        {searching && noEndpoints && folders.every((folder) => !folder.items.length) && <p className="tree-empty">Nothing matches “{query.trim()}”.</p>}
      </div>

      <PanelResizer side="left" label="Resize explorer" width={panels.sidebarWidth} min={200} max={480} onChange={(sidebarWidth) => setPanels({ sidebarWidth })} />
    </nav>
  )
}
