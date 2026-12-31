import { writeFileSync, mkdirSync } from 'node:fs'
import { resolve, join } from 'node:path'
import { pathToFileURL } from 'node:url'
export function generate(
  origin = process.env.RAILWAY_API_ORIGIN,
  dir = 'dist',
) {
  const value = origin?.trim().replace(/\/+$/, '') || ''
  let rules = ''
  if (value) {
    const invalid = new Error(
      'RAILWAY_API_ORIGIN must be a bare HTTPS origin without credentials, path, query or fragment.',
    )
    if (!/^https:\/\/[^\s/?#@\\]+$/.test(value)) throw invalid
    let url
    try {
      url = new URL(value)
    } catch {
      throw invalid
    }
    rules = '/api/*  ' + url.origin + '/api/:splat  200!\n'
  } else
    console.info(
      'Local SPA build only. Set RAILWAY_API_ORIGIN in Netlify before deploying to enable the API proxy.',
    )
  mkdirSync(dir, { recursive: true })
  writeFileSync(join(dir, '_redirects'), rules + '/* /index.html 200\n')
}
if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(resolve(process.argv[1])).href
)
  generate()
