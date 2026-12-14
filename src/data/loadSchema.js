// A glob does not fail the build when the file is absent, so the app can explain
// what to do instead of showing a blank page.
const files = import.meta.glob('./schema.json', { eager: true, import: 'default' })

export const schema = files['./schema.json'] ?? null
