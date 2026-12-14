import CallChain from './CallChain.jsx'
import { LinkList, Section } from './DetailSection.jsx'
import VerbBadge from './VerbBadge.jsx'

const unique = (...lists) => [...new Set(lists.flat())].sort()
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`

function access(auth) {
  if (auth.anonymous) return 'Anyone, no sign-in'
  if (auth.roles.length) return `Signed in as ${auth.roles.join(', ')}`
  if (auth.required || auth.signInByDefault) return 'Any signed-in user'
  return 'No authorisation attribute found'
}

function Request({ endpoint }) {
  return (
    <>
      <Section title="Access">
        <p className="access">{access(endpoint.auth)}</p>
        {endpoint.auth.policies.length > 0 && <p className="access">Policy: {endpoint.auth.policies.join(', ')}</p>}
      </Section>
      <Section title="Parameters" count={endpoint.parameters.length}>
        {endpoint.parameters.length === 0 && <p className="none">None</p>}
        <ul className="facts">
          {endpoint.parameters.map((p) => (
            <li key={p.name}>
              <code>{p.name}</code>
              <span>
                {p.type}, from {p.source}
              </span>
            </li>
          ))}
        </ul>
      </Section>
      <Section title="Returns">
        <p className="facts">{endpoint.produces ?? endpoint.returnType}</p>
      </Section>
    </>
  )
}

/** An endpoint, or a background job that reaches the database. */
export default function EndpointDetail({ item, catalog }) {
  const endpoint = item.object
  const { apis } = catalog
  const reads = unique(endpoint.tables.read, endpoint.viaProcedures.read)
  const writes = unique(endpoint.tables.write, endpoint.viaProcedures.write)
  const links = (ids) => ids.map(catalog.table).filter(Boolean)
  const procedures = endpoint.procedures.map((id) => catalog.byId.get(`procedure:${id}`)).filter(Boolean)

  return (
    <>
      <div className="detail-intro">
        <h2>
          {!endpoint.background && <VerbBadge verb={endpoint.verb} />} {endpoint.background ? item.label : endpoint.route}
        </h2>
        <p className="endpoint-where">
          {endpoint.background ? 'Runs without a request. ' : `${endpoint.controller ?? 'Minimal API'}.${endpoint.action} · `}
          {endpoint.file.split('/').pop()}:{endpoint.line}
        </p>
        <p>
          {endpoint.queryCount
            ? `Reads ${plural(reads.length, 'table')}, writes ${writes.length}, calls ${plural(endpoint.procedures.length, 'stored procedure')}.`
            : 'No database access was found.'}
        </p>
      </div>
      {!endpoint.background && <Request endpoint={endpoint} />}
      <Section title="Call chain">
        <CallChain chain={endpoint.chain} apis={apis} catalog={catalog} />
      </Section>
      {procedures.length > 0 && <LinkList title="Stored procedures" items={procedures} />}
      <LinkList title="Tables read" items={links(reads)} />
      <LinkList title="Tables written" items={links(writes)} />
    </>
  )
}
