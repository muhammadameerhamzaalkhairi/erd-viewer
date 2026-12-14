import ItemLink from './ItemLink.jsx'

export function Section({ title, count, action, children }) {
  return (
    <section className="section">
      <div className="section-header">
        <h3>
          {title}
          {count !== undefined && <span className="count">{count}</span>}
        </h3>
        {action}
      </div>
      {children}
    </section>
  )
}

/** A titled list of clickable names. Says "None" rather than disappearing. */
export function LinkList({ title, items }) {
  return (
    <Section title={title} count={items.length}>
      {items.length === 0 ? (
        <p className="none">None</p>
      ) : (
        <div className="links">
          {items.map((item) => (
            <ItemLink key={item.key} item={item} />
          ))}
        </div>
      )}
    </Section>
  )
}
