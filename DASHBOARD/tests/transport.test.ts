// @vitest-environment node
import { it, expect, vi } from 'vitest'
import { createServer } from 'vite'
import { createServer as listen } from 'node:http'
import { once } from 'node:events'
import type { AddressInfo } from 'node:net'
import { apiProxy } from '../vite.config'
import { live } from '../src/api'
it('forwards writes and subsequent reads through Vite to an isolated loopback upstream', async () => {
  const writes = [
    ['/service-orders/10/cancel', { reason: 'Requested' }],
    [
      '/appointments',
      {
        vehicleId: 2,
        serviceTypeIds: [1],
        requestedDatetime: '2090-02-01T09:00:00.000Z',
        problemDescription: 'Inspection',
      },
    ],
    [
      '/technician/orders/11/work-logs',
      { activityDescription: 'Inspection', diagnosticResult: 'Checked' },
    ],
  ] as const
  const calls: unknown[] = []
  const server = listen(async (req, res) => {
    let raw = ''
    for await (const chunk of req) raw += chunk
    calls.push([
      req.method,
      req.url,
      req.headers.authorization,
      raw ? JSON.parse(raw) : null,
    ])
    res.writeHead(200, { 'Content-Type': 'application/json' })
    res.end(JSON.stringify({ received: calls.length }))
  })
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  const origin = (a: AddressInfo) => 'http://127.0.0.1:' + a.port
  const upstream = origin(server.address() as AddressInfo)
  const proxy = await createServer({
    configFile: false,
    logLevel: 'silent',
    optimizeDeps: { noDiscovery: true },
    server: {
      host: '127.0.0.1',
      port: 0,
      open: false,
      watch: null,
      hmr: false,
      proxy: apiProxy(upstream),
    },
  })
  try {
    await proxy.listen()
    const local = origin(proxy.httpServer!.address() as AddressInfo)
    const send = globalThis.fetch
    vi.stubGlobal('fetch', (path: string, o: RequestInit) =>
      send(local + path, o),
    )
    const request = live('synthetic')
    for (const [p, b] of writes) await request(p, 'POST', b)
    expect(await request('/appointments')).toEqual({ received: 4 })
    expect(calls).toEqual([
      ...writes.map(([p, b]) => ['POST', '/api/v1' + p, 'Bearer synthetic', b]),
      ['GET', '/api/v1/appointments', 'Bearer synthetic', null],
    ])
  } finally {
    vi.unstubAllGlobals()
    await proxy.close()
    server.closeAllConnections()
    server.close()
  }
}, 15000)
