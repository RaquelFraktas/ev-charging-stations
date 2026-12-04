import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// Dev: Vite on :5173 proxies /api to Rails on :3000 (no CORS, no keys in the browser).
// Build: output goes to Rails' public/ so `bin/rails s` serves the whole app.
export default defineConfig({
  plugins: [react()],
  server: {
    proxy: { '/api': 'http://localhost:3000' },
  },
  build: {
    outDir: '../public',
    emptyOutDir: false,
  },
})
