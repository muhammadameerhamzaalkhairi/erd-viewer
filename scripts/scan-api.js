// npm run scan:api - reads the backend named in erd.config(.local).json and writes
// src/data/api.json. The backend is only read.
import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { printReport } from './api-scanner/report.js'
import { scan } from './api-scanner/scan.js'
import { ConfigError, readConfig, readSources } from './api-scanner/sources.js'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const schemaPath = join(root, 'src/data/schema.json')
const outputPath = join(root, 'src/data/api.json')

const stop = (message) => {
  console.error(message)
  process.exit(1)
}

if (!existsSync(schemaPath)) stop('src/data/schema.json is missing. Run "npm run parse" first.')

let sources
try {
  sources = readSources(readConfig(root))
} catch (error) {
  if (error instanceof ConfigError) stop(error.message)
  throw error
}
if (!sources.length) stop('No C# files were found. Check backendPath, include and exclude.')

const api = scan(sources, JSON.parse(readFileSync(schemaPath, 'utf8')))
writeFileSync(outputPath, `${JSON.stringify(api)}\n`)
printReport(api, sources)
console.log(`\nWrote src/data/api.json`)
