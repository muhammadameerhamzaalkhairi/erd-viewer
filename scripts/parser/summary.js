// One plain-language line per object, built from simple rules.

const count = (n, noun) => `${n} ${noun}${n === 1 ? '' : 's'}`
const joinWords = (parts) => (parts.length > 1 ? `${parts.slice(0, -1).join(', ')} and ${parts.at(-1)}` : parts[0])
const shortName = (id) => id.split('.').at(-1)

export function summarize(kind, module) {
  const actions = []
  const sources = []
  if (module.reads.length) sources.push(count(module.reads.length, 'table'))
  if (module.usesViews.length) sources.push(count(module.usesViews.length, 'view'))
  if (sources.length) actions.push(`reads from ${joinWords(sources)}`)

  const targets = module.writes.length + module.writesViews.length
  if (targets === 1) actions.push(`writes to ${shortName(module.writes[0] ?? module.writesViews[0])}`)
  else if (targets) actions.push(`writes to ${count(targets, 'table')}`)
  if (module.calls.length === 1) actions.push(`calls ${shortName(module.calls[0])}`)
  else if (module.calls.length) actions.push(`calls ${count(module.calls.length, 'other routine')}`)

  const text = actions.length ? joinWords(actions) : 'does not use any table directly'
  if (kind === 'trigger') {
    const when = `${module.timing.toLowerCase()} ${module.events.join(' or ')}`
    return `Runs ${when} on ${shortName(module.onTable ?? 'unknown')}; ${text}.`
  }
  return `${text[0].toUpperCase()}${text.slice(1)}.`
}
