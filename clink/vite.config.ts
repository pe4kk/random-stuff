import react from '@vitejs/plugin-react'
import { defineConfig } from 'vitest/config'

export default defineConfig({
  // Chemins relatifs : le site construit marche aussi dans un sous-dossier (GitHub Pages…).
  base: './',
  plugins: [react()],
  test: { include: ['tests/**/*.test.ts'], testTimeout: 20_000 },
})
