import { useEffect, useMemo, useRef, useState } from 'react'
import { Columns3, Eye, Route, Search, SquareFunction, SquareTerminal, Table2, Zap } from 'lucide-react'
import { useViewStore } from '../store/useViewStore.js'
import { buildSearchIndex, search } from '../utils/search.js'

const ICONS = { table: Table2, column: Columns3, view: Eye, procedure: SquareTerminal, function: SquareFunction, trigger: Zap, endpoint: Route }
const icon = { size: 14, strokeWidth: 1.75, 'aria-hidden': true }

/** Ctrl+K search. A native dialog gives focus trapping and Esc for free. */
export default function SearchDialog({ catalog }) {
  const dialog = useRef(null)
  const list = useRef(null)
  const [query, setQuery] = useState('')
  const [active, setActive] = useState(0)
  const select = useViewStore((state) => state.select)
  const setSearchOpen = useViewStore((state) => state.setSearchOpen)
  const index = useMemo(() => buildSearchIndex(catalog), [catalog])
  const groups = search(index, query)
  const results = groups.flatMap((group) => group.entries)

  useEffect(() => {
    if (!dialog.current.open) dialog.current.showModal()
  }, [])
  useEffect(() => {
    list.current?.querySelector('[aria-selected="true"]')?.scrollIntoView({ block: 'nearest' })
  }, [active, query])

  const choose = (entry) => {
    // Close first, so that returning focus cannot undo the new selection.
    dialog.current.close()
    setSearchOpen(false)
    select(entry.item, { column: entry.column })
  }

  const onKeyDown = (event) => {
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      const step = event.key === 'ArrowDown' ? 1 : -1
      if (results.length) setActive((active + step + results.length) % results.length)
      event.preventDefault()
    } else if (event.key === 'Enter' && results[active]) {
      choose(results[active])
      event.preventDefault()
    }
  }

  return (
    <dialog
      ref={dialog}
      className="palette"
      aria-label="Search the database"
      onClose={() => setSearchOpen(false)}
      // Only a click on the backdrop has the dialog itself as its target.
      onClick={(event) => event.target === dialog.current && dialog.current.close()}
    >
      <div className="palette-input">
        <Search {...icon} />
        <input
          type="text"
          value={query}
          onChange={(event) => {
            setQuery(event.target.value)
            setActive(0)
          }}
          onKeyDown={onKeyDown}
          placeholder="Search tables, columns, procedures, endpoints"
          role="combobox"
          aria-label="Search the database"
          aria-expanded={results.length > 0}
          aria-controls="palette-results"
          aria-activedescendant={results[active] ? `result-${results[active].key}` : undefined}
          spellCheck={false}
          autoFocus
        />
      </div>

      <div className="palette-results" id="palette-results" role="listbox" ref={list}>
        {groups.map((group) => (
          <div key={group.group} role="group" aria-label={group.title}>
            <div className="palette-group">
              {group.title}
              <span>{group.total > group.entries.length ? `${group.entries.length} of ${group.total}` : group.total}</span>
            </div>
            {group.entries.map((entry) => {
              const Icon = ICONS[entry.group]
              return (
                <div
                  key={entry.key}
                  id={`result-${entry.key}`}
                  className="palette-row"
                  role="option"
                  aria-selected={entry === results[active]}
                  onMouseMove={() => setActive(results.indexOf(entry))}
                  onClick={() => choose(entry)}
                >
                  <Icon {...icon} />
                  <span>{entry.label}</span>
                  {entry.detail && <span className="palette-detail">{entry.detail}</span>}
                </div>
              )
            })}
          </div>
        ))}
      </div>

      <p className="palette-hint">
        {!query.trim() ? 'Type part of a name, or table.column' : results.length ? 'Up and down to move, Enter to open, Esc to close' : 'Nothing matches'}
      </p>
    </dialog>
  )
}
