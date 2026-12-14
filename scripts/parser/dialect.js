// Scores syntax that is specific to one database. Comments and strings are removed
// first so that prose or data cannot influence the result.

const SIGNALS = {
  tsql: [/^\s*GO\s*$/gim, /\[\w+\]/g, /\bdbo\./gi, /\bNVARCHAR\b/gi, /\bIDENTITY\s*\(/gi, /@@\w+/g, /\bCREATE\s+OR\s+ALTER\b/gi],
  mysql: [/`\w+`/g, /\bAUTO_INCREMENT\b/gi, /^\s*DELIMITER\b/gim, /\bENGINE\s*=/gi, /\bUNSIGNED\b/gi],
  postgres: [/\$\w*\$/g, /\b(BIG)?SERIAL\b/gi, /::\s*\w+/g, /\bLANGUAGE\s+(plpgsql|sql)\b/gi, /\bTIMESTAMPTZ\b/gi],
}

export function stripCommentsAndStrings(sql) {
  return sql.replace(/\/\*[\s\S]*?\*\/|--[^\n]*|'(?:[^']|'')*'/g, (match) => (match[0] === "'" ? "''" : ' '))
}

export function detectDialect(sql) {
  // $$ bodies must survive string stripping, so PostgreSQL is scored on them too.
  const code = stripCommentsAndStrings(sql)
  const scores = {}
  for (const [name, patterns] of Object.entries(SIGNALS)) {
    scores[name] = patterns.reduce((sum, pattern) => sum + (code.match(pattern)?.length ?? 0), 0)
  }
  const [best, score] = Object.entries(scores).sort((a, b) => b[1] - a[1])[0]
  // Plain ANSI SQL has no signals; PostgreSQL is the closest to the standard.
  return { dialect: score > 0 ? best : 'postgres', scores, confident: score > 0 }
}

export const DIALECT_NAMES = { tsql: 'SQL Server (T-SQL)', mysql: 'MySQL', postgres: 'PostgreSQL' }
export const DEFAULT_SCHEMA = { tsql: 'dbo', mysql: '', postgres: 'public' }
