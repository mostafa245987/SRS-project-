import { defineConfig } from 'vitest/config'
import { loadEnv } from 'vite'
import react from '@vitejs/plugin-react'
export function apiProxy(target?: string) {
  return {
    '/api': {
      target: target?.trim() || 'http://127.0.0.1:3000',
      changeOrigin: true,
    },
  }
}
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_')
  const proxy = apiProxy(env.VITE_API_TARGET)
  return {
    plugins: [react()],
    server: { proxy },
    preview: { proxy },
    test: {
      env: { VITE_API_BASE_URL: '' },
      environment: 'jsdom',
      setupFiles: ['./tests/setup.ts'],
    },
    build: {
      rollupOptions: {
        output: {
          manualChunks(id) {
            if (id.includes('node_modules')) {
              if (
                /recharts|d3-|victory|redux|immer|decimal.js|reselect|react-smooth/.test(
                  id,
                )
              )
                return 'charts'
              return 'vendor'
            }
          },
        },
      },
    },
  }
})
