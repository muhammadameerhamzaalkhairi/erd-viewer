import react from '@vitejs/plugin-react'
import { existsSync } from 'node:fs'
import { rename } from 'node:fs/promises'
import { join } from 'node:path'
import { defineConfig } from 'vite'
import { viteSingleFile } from 'vite-plugin-singlefile'

const EXPORT_NAME = 'erd-explorer.html'

// The export is something you hand to people, so give it a name that says what it is.
const nameExport = () => ({
  name: 'name-export',
  async writeBundle({ dir }) {
    await rename(join(dir, 'index.html'), join(dir, EXPORT_NAME))
    // Whoever shares the file should know what is in it.
    if (existsSync(new URL('src/data/api.json', import.meta.url))) this.warn(`${EXPORT_NAME} includes the API Explorer data, with code from your backend.`)
  },
})

// `--mode single` inlines scripts, styles and fonts into one file that opens from disk.
export default defineConfig(({ mode }) => ({
  plugins: [react(), ...(mode === 'single' ? [viteSingleFile(), nameExport()] : [])],
}))
