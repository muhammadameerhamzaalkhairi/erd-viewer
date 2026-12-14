import { memo, useMemo } from 'react'
import { highlightSql } from '../utils/highlightSql.js'

/** Read-only SQL with light syntax colouring. */
function SqlBlock({ sql }) {
  const tokens = useMemo(() => highlightSql(sql), [sql])
  return (
    <pre className="sql" tabIndex={0} aria-label="SQL source">
      <code>
        {tokens.map((token, i) =>
          token.type ? (
            <span key={i} className={`sql-${token.type}`}>
              {token.text}
            </span>
          ) : (
            token.text
          ),
        )}
      </code>
    </pre>
  )
}

export default memo(SqlBlock)
