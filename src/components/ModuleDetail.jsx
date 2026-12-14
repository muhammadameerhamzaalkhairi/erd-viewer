import CopyButton from './CopyButton.jsx'
import { LinkList, Section } from './DetailSection.jsx'
import SqlBlock from './SqlBlock.jsx'
import UsedByApis from './UsedByApis.jsx'

function Parameters({ parameters }) {
  return (
    <Section title="Parameters" count={parameters.length}>
      {parameters.length === 0 && <p className="none">None</p>}
      <ul className="facts">
        {parameters.map((p) => (
          <li key={p.name}>
            <code>{p.name}</code>
            <span>
              {p.type}
              {p.direction !== 'in' && `, ${p.direction === 'out' ? 'output' : p.direction}`}
              {p.default !== null && `, default ${p.default}`}
            </span>
          </li>
        ))}
      </ul>
    </Section>
  )
}

/** A view, procedure, function or trigger. */
export default function ModuleDetail({ item, catalog }) {
  const module = item.object
  const tables = (ids) => ids.map(catalog.table)
  return (
    <>
      <div className="detail-intro">
        <h2>{item.label}</h2>
        <p>{module.summary}</p>
      </div>
      {item.kind === 'procedure' && catalog.apis && <UsedByApis entries={catalog.apis.byProcedure.get(module.id) ?? []} />}
      {item.kind === 'trigger' && module.onTable && <LinkList title="Runs on" items={[catalog.table(module.onTable)]} />}
      {item.kind !== 'view' && item.kind !== 'trigger' && <Parameters parameters={module.parameters} />}
      <LinkList title="Tables read" items={tables(module.reads)} />
      {module.readsViaViews.length > 0 && <LinkList title="Tables read through a view" items={tables(module.readsViaViews)} />}
      {item.kind !== 'view' && <LinkList title="Tables written" items={tables(module.writes)} />}
      {module.writesViews.length > 0 && <LinkList title="Views written" items={module.writesViews.map(catalog.view)} />}
      {module.usesViews.length > 0 && <LinkList title="Views used" items={module.usesViews.map(catalog.view)} />}
      {module.calls.length > 0 && <LinkList title="Calls" items={module.calls.map(catalog.findRoutine)} />}
      <Section title="SQL" action={<CopyButton text={module.sql} label="Copy SQL" />}>
        <SqlBlock sql={module.sql} />
      </Section>
    </>
  )
}
