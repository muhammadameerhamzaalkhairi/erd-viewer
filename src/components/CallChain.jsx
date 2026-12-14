// Controller > Service > Repository > database, read from top to bottom.
import QueryCard from './QueryCard.jsx'

const LAYERS = { controller: 'Controller', service: 'Service', repository: 'Repository', helper: 'Helper', data: 'Database' }

function Step({ step, depth, apis, catalog }) {
  const method = apis.methods[step.method]
  return (
    <li>
      <div className="hop">
        <span className="hop-layer">{LAYERS[method.layer]}</span>
        <span className="hop-name">
          {method.class}.{method.method}
        </span>
        <span className="hop-file" title={method.file}>
          {method.file.split('/').pop()}:{method.line}
        </span>
      </div>
      {method.queries.map((query, i) => (
        <QueryCard key={i} query={query} catalog={catalog} />
      ))}
      {step.children.length > 0 && (
        // Deep chains stop indenting so the SQL keeps its width.
        <ol className={depth < 4 ? 'chain is-nested' : 'chain'}>
          {step.children.map((child) => (
            <Step key={child.method} step={child} depth={depth + 1} apis={apis} catalog={catalog} />
          ))}
        </ol>
      )}
    </li>
  )
}

export default function CallChain({ chain, apis, catalog }) {
  return (
    <ol className="chain">
      <Step step={chain} depth={0} apis={apis} catalog={catalog} />
    </ol>
  )
}
