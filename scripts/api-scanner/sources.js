// Reads erd.config(.local).json and the backend's C# files. Read-only: nothing in
// the backend folder is ever written.
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { join, resolve } from 'node:path'

const DEFAULT_EXCLUDE = ['bin', 'obj', 'Migrations', 'Tests', 'node_modules']

export class ConfigError extends Error {}

export function readConfig(root) {
  let config = {}
  for (const name of ['erd.config.json', 'erd.config.local.json']) {
    const file = join(root, name)
    if (!existsSync(file)) continue
    try {
      config = { ...config, ...JSON.parse(readFileSync(file, 'utf8')) }
    } catch (error) {
      throw new ConfigError(`${name} is not valid JSON: ${error.message}`)
    }
  }
  const help = 'Set "backendPath" in erd.config.local.json to the folder of your ASP.NET Core project.'
  if (!config.backendPath) throw new ConfigError(`No backend folder is configured.\n${help}`)
  const backendPath = resolve(root, config.backendPath)
  if (!existsSync(backendPath) || !statSync(backendPath).isDirectory()) {
    throw new ConfigError(`backendPath is not a folder: ${backendPath}\n${help}`)
  }
  return { backendPath, include: config.include ?? [], exclude: config.exclude ?? DEFAULT_EXCLUDE }
}

/** "**" spans folders, "*" does not. A pattern without "/" matches any path segment. */
export function matcher(pattern) {
  const body = pattern
    .replace(/[.+^${}()|[\]\\]/g, '\\$&')
    .replace(/\*\*\/?|\*|\?/g, (m) => (m.startsWith('**') ? '(?:.*/)?' : m === '*' ? '[^/]*' : '[^/]'))
    .replace(/\(\?:\.\*\/\)\?$/, '.*')
  const test = new RegExp(pattern.includes('/') ? `^${body}(/.*)?$` : `(^|/)${body}(/|$)`, 'i')
  return (path) => test.test(path)
}

export function readSources({ backendPath, include, exclude }) {
  const excluded = exclude.map(matcher)
  const included = include.map(matcher)
  const sources = []
  const walk = (folder, prefix) => {
    for (const entry of readdirSync(folder, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const path = prefix + entry.name
      if (entry.name.startsWith('.') || excluded.some((test) => test(path))) continue
      if (entry.isDirectory()) walk(join(folder, entry.name), `${path}/`)
      else if (entry.isFile() && entry.name.endsWith('.cs') && (!included.length || included.some((test) => test(path)))) {
        sources.push({ path, text: readFileSync(join(folder, entry.name), 'utf8') })
      }
    }
  }
  walk(backendPath, '')
  return sources
}
