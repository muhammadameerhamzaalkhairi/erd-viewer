// api.json is optional (it is not committed): without it only the APIs folder is empty.
const files = import.meta.glob('./api.json', { eager: true, import: 'default' })

export const api = files['./api.json'] ?? null
