import react from '@vitejs/plugin-react'
import { rename } from 'node:fs/promises'
import { join } from 'node:path'
import { defineConfig } from 'vite'
import { viteSingleFile } from 'vite-plugin-singlefile'

const EXPORT_NAME = 'erd-explorer.html'

// The export is something you hand to people, so give it a name that says what it is.
const nameExport = () => ({
  name: 'name-export',
  writeBundle: ({ dir }) => rename(join(dir, 'index.html'), join(dir, EXPORT_NAME)),
})

// `--mode single` inlines scripts, styles and fonts into one file that opens from disk.
export default defineConfig(({ mode }) => ({
  plugins: [react(), ...(mode === 'single' ? [viteSingleFile(), nameExport()] : [])],
}))
