// The reverse direction: endpoints that use a table or a procedure.
import { useViewStore } from '../store/useViewStore.js'
import { Section } from './DetailSection.jsx'
import { accessText } from '../data/apiUsage.js'
import EndpointName from './EndpointName.jsx'

// Procedures say how they are reached; tables say what is done to them.
const note = ({ through, read, write }) => {
  if (through === undefined) return accessText({ read, write })
  return through ? `through ${through}` : ''
}

/** entries: [{ item, read, write }] for a table, [{ item, through }] for a procedure. */
export default function UsedByApis({ entries }) {
  const select = useViewStore((state) => state.select)
  return (
    <Section title="Used by APIs" count={entries.length}>
      {entries.length === 0 ? (
        <p className="none">None</p>
      ) : (
        <ul className="used-by">
          {entries.map((entry) => (
            <li key={entry.item.key}>
              <button type="button" onClick={() => select(entry.item)} title={`${entry.item.verb ?? ''} ${entry.item.object.route ?? entry.item.label}`.trim()}>
                <EndpointName item={entry.item} />
                <span className="used-note">{note(entry)}</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </Section>
  )
}
