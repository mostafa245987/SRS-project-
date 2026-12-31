import { expect, it } from 'vitest'
import { mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { generate } from '../scripts/generate-redirects.mjs'
function rules(origin: string) {
  const dir = mkdtempSync(
    join(process.cwd(), 'node_modules', 'test-redirects-'),
  )
  try {
    generate(origin, dir)
    return readFileSync(join(dir, '_redirects'), 'utf8')
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
}
it('prioritizes the forced API proxy over the SPA fallback', () =>
  expect(rules(' https://backend.example.test/ ')).toBe(
    '/api/*  https://backend.example.test/api/:splat  200!\n/* /index.html 200\n',
  ))
it.each([
  'http://backend.example.test',
  'https://backend.example.test/path',
  'https://user@host',
  'https://host\n/evil',
])('rejects %s', (v) => expect(() => rules(v)).toThrow('HTTPS'))
it('writes only the SPA rule without an origin', () =>
  expect(rules('')).toBe('/* /index.html 200\n'))
