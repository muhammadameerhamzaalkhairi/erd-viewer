import { useViewStore } from '../store/useViewStore.js'

/** A name in the detail panel that selects that table, view or routine. */
export default function ItemLink({ item }) {
  const select = useViewStore((state) => state.select)
  return (
    <button type="button" className="link" onClick={() => select(item)}>
      {item.label}
    </button>
  )
}
