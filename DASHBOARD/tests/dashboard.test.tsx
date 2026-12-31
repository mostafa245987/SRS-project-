import { it, expect, vi } from 'vitest'
import {
  fireEvent,
  screen,
  render,
  act,
  waitFor,
  within,
} from '@testing-library/react'
import { readFileSync, readdirSync } from 'node:fs'
import App from '../src/App'
import { identity } from '../src/demo'
import { type Role } from '../src/domain'
import { loadDetail } from '../src/api'

const prefix = '/api/v1'
const vehicle = {
  vehicleId: 5,
  make: 'Toyota',
  model: 'Corolla',
  plateNumber: 'T 5',
  modelYear: 2021,
  currentOdometerKm: 34000,
}
const service = {
  serviceTypeId: 8,
  name: 'Filter replacement',
  standardPrice: '150.00',
}
const staff = {
  ...identity('ADMIN'),
  employeeId: 16,
  isActive: true,
  email: 'admin@example.test',
}
const privateData = {
  work_logs: ['PRIVATE-A'],
  diagnostic_notes: 'PRIVATE-B',
  inspection_findings: 'PRIVATE-C',
  work_notes: 'PRIVATE-D',
  part_usage: { notes: 'PRIVATE-E' },
  invoices: { notes: 'PRIVATE-F' },
  payments: { notes: 'PRIVATE-G' },
  workLogs: [{ activityDescription: 'PRIVATE-H' }],
  notes: 'PRIVATE-I',
}
const response = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status })
type Call = { path: string; method: string; body: any; auth?: string }
function mock(
  role: Role,
  status = 'PENDING',
  intercept?: (c: Call) => Response | Promise<Response> | undefined,
) {
  const calls: Call[] = []
  const row = {
    serviceOrderId: 19,
    orderNumber: 'SO-19',
    vehicleName: 'Toyota Corolla',
    status,
    plateNumber: vehicle.plateNumber,
    customerName: 'Ali',
    receivedAt: new Date().toISOString(),
    ...privateData,
  }
  const data: Record<string, unknown> = {
    '/auth/login': { user: identity(role), token: 'fixture' },
    '/appointments': { appointments: [] },
    '/service-types': { serviceTypes: [service] },
    '/advisor/orders': { orders: [row] },
    '/advisor/customers?includeInactive=true': { customers: [] },
    '/advisor/intake-options': {
      customers: [{ fullName: 'Ali', vehicles: [vehicle] }],
    },
    '/advisor/technicians': { technicians: [] },
    '/admin/overview': {
      overdueOrders: [],
      statusCounts: { PENDING: 1 },
      lowStockParts: [],
    },
    '/admin/employees': { employees: [staff] },
    '/customer/vehicles': { vehicles: [vehicle] },
    '/vehicles/5/history': { vehicle, history: [row] },
    '/technician/orders': { orders: [row] },
    '/technician/orders/19/work': {
      order: { ...row, canEditWork: true },
      workLogs: [],
      items: [],
    },
    '/service-orders/19/details': {
      order: { ...row, vehicle },
      estimate: {
        items: [
          {
            ...privateData,
            description: 'Service',
            lineType: 'SERVICE',
            quantity: '1',
            unitPrice: '20',
          },
        ],
        currency: 'EGP',
        versionNumber: 2,
        versionHash: 'a'.repeat(64),
        total: '20.00',
        ...privateData,
      },
      ...privateData,
    },
    '/service-orders/19/invoice': {
      invoice: {
        ...privateData,
        serviceOrderId: 19,
        invoiceNumber: 'INV-19',
        paymentStatus: 'PAID',
        lines: [privateData],
        totalAmount: '20',
        currency: 'EGP',
      },
    },
  }
  const fetcher = vi.fn(async (url: string, options: RequestInit) => {
    const path = url.slice(prefix.length),
      method = options.method!,
      auth = (options.headers as Record<string, string>).Authorization
    if (!url.startsWith(prefix + '/')) throw Error('Unexpected path')
    const call = {
      path,
      method,
      auth,
      body: options.body ? JSON.parse(String(options.body)) : undefined,
    }
    calls.push(call)
    const override = intercept?.(call)
    if (override) return override
    if (path === '/service-orders/19/cancel') {
      row.status = 'CANCELLED'
      data['/service-orders/19/details'] = { order: { ...row, vehicle } }
    }
    if (method === 'GET' && !data[path]) throw Error('Unexpected read ' + path)
    return response(data[path] ?? {})
  })
  vi.stubGlobal('fetch', fetcher)
  return {
    calls,
    data,
    count: (path: string) =>
      calls.filter((c) => c.method === 'GET' && c.path === path).length,
  }
}
const button = (name: string) => screen.getByRole('button', { name })
const click = (name: string) => fireEvent.click(button(name))
const type = (label: string, value: string) =>
  fireEvent.change(screen.getByLabelText(label), { target: { value } })
function submit() {
  render(<App />)
  type('Username', ' user ')
  type('Password', 'test')
  click('Sign in')
}
async function open(page: string) {
  history.replaceState({}, '', page)
  submit()
  await screen.findByRole('table')
}
async function order() {
  await open('/orders')
  click('SO-19')
  return within(await screen.findByRole('dialog'))
}
it('stays signed out on connection failure and allows retry', async () => {
  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(Error('offline')))
  submit()
  expect(await screen.findByRole('alert')).toHaveTextContent(
    'Could not connect',
  )
  expect(screen.queryByRole('navigation')).toBeNull()
  click('Retry sign in')
  await screen.findByRole('alert')
  expect(fetch).toHaveBeenCalledTimes(2)
})
it('rejects an invalid success response', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => response({ user: identity('ADMIN') })),
  )
  submit()
  expect(await screen.findByRole('alert')).toHaveTextContent('Invalid sign-in')
  expect(screen.queryByRole('navigation')).toBeNull()
})
it('only explicit preview enters offline mode and never requests data on role switch or focus', async () => {
  vi.stubGlobal('fetch', vi.fn())
  render(<App />)
  click('Preview Offline Demo')
  await screen.findByText('Order completion')
  expect(screen.getByText('Demo Mode')).toBeVisible()
  for (const role of ['ADMIN', 'CUSTOMER', 'TECHNICIAN', 'SERVICE_ADVISOR']) {
    type('Preview role', role)
    await screen.findByText('Order completion')
    fireEvent.focus(window)
  }
  click('Sign Out')
  expect(fetch).not.toHaveBeenCalled()
})
const permissions: [Role, string, string[]][] = [
  [
    'SERVICE_ADVISOR',
    '/admin/users',
    ['/', '/orders', '/appointments', '/customers'],
  ],
  ['ADMIN', '/customers', ['/', '/admin/users']],
  ['CUSTOMER', '/customers', ['/', '/orders', '/appointments']],
  ['TECHNICIAN', '/appointments', ['/', '/orders']],
]
it.each(permissions)(
  '%s enforces navigation and direct routes',
  async (role, blocked, paths) => {
    const { calls } = mock(role)
    history.replaceState({}, '', blocked)
    submit()
    await screen.findByText('Order completion')
    expect(location.pathname).toBe('/')
    expect(
      screen.getAllByRole('link').map((a) => a.getAttribute('href')),
    ).toEqual(paths)
    expect(calls[0]).toMatchObject({
      method: 'POST',
      path: '/auth/login',
      body: { username: 'user', password: 'test' },
    })
    expect(calls.slice(1).every((c) => c.auth === 'Bearer fixture')).toBe(true)
    act(() => {
      history.pushState({}, '', blocked)
      window.dispatchEvent(new PopStateEvent('popstate'))
    })
    expect(location.pathname).toBe('/')
  },
)
it('filters internal fields from customer history, details, estimate and invoice', async () => {
  const { data, calls } = mock('CUSTOMER', 'COMPLETED')
  const dialog = await order()
  await dialog.findByText(/INV-19/)
  expect(document.body.textContent).not.toContain('PRIVATE-')
  expect(
    calls.every(
      (c) =>
        !c.path.startsWith('/technician') && !c.path.startsWith('/advisor'),
    ),
  ).toBe(true)
  const detail = await loadDetail(
    async (p) => data[p],
    'CUSTOMER',
    {
      serviceOrderId: 19,
      orderNumber: 'SO-19',
      status: 'COMPLETED',
      vehicleName: 'Toyota',
      plateNumber: 'T',
    },
    new AbortController().signal,
  )
  expect(JSON.stringify(detail)).not.toContain('PRIVATE-')
  expect(screen.queryByText('Cancel order')).toBeNull()
})
it('submits the exact customer revision and re-reads the estimate', async () => {
  const { calls, count } = mock('CUSTOMER')
  const drawer = await order()
  await drawer.findByText('Confirm decision')
  type('Estimate decision', 'APPROVED')
  click('Confirm decision')
  await waitFor(() => expect(count('/service-orders/19/details')).toBe(2))
  expect(calls).toContainEqual(
    expect.objectContaining({
      method: 'POST',
      path: '/service-orders/19/estimate/decision',
      body: {
        decision: 'APPROVED',
        versionNumber: 2,
        versionHash: 'a'.repeat(64),
      },
    }),
  )
})
it('confirms cancellation and refreshes both advisor list and details immediately', async () => {
  const { calls, count } = mock('SERVICE_ADVISOR')
  const drawer = await order()
  await drawer.findByText('Cancel order')
  click('Cancel order')
  expect(calls.some((c) => c.path.endsWith('/cancel'))).toBe(false)
  type('Cancellation reason', 'Owner request')
  click('Confirm cancellation')
  await drawer.findAllByText('Cancelled')
  expect(calls).toContainEqual({
    method: 'POST',
    path: '/service-orders/19/cancel',
    auth: 'Bearer fixture',
    body: {
      reason: 'Owner request',
      customerApprovedCancellation: false,
      customerRefusedDelay: false,
    },
  })
  expect(count('/advisor/orders')).toBe(2)
  expect(count('/service-orders/19/details')).toBe(2)
})
it.each(['CUSTOMER', 'SERVICE_ADVISOR'] as Role[])(
  'FR-03 %s books with real identifiers and refetches',
  async (role) => {
    const { calls, count } = mock(role)
    await open('/appointments')
    click('New appointment')
    type('Vehicle', '5')
    type('Workshop time (UTC+02:00)', '2090-10-11T14:00')
    fireEvent.click(screen.getByLabelText(service.name))
    type('Problem description', 'Inspection')
    click('Book appointment')
    await waitFor(() => expect(count('/appointments')).toBe(2))
    expect(calls).toContainEqual({
      path: '/appointments',
      method: 'POST',
      auth: 'Bearer fixture',
      body: {
        vehicleId: 5,
        serviceTypeIds: [8],
        requestedDatetime: '2090-10-11T12:00:00.000Z',
        problemDescription: 'Inspection',
      },
    })
  },
)
it('FR-09 appends a sample without auto-writing then saves and refetches technician work', async () => {
  const { calls, count } = mock('TECHNICIAN', 'IN_SERVICE', (c) =>
    c.path.endsWith('/demo')
      ? response(
          c.method === 'GET'
            ? { fictionalOnly: true, fixtures: [{ id: 'A', readings: {} }] }
            : { classId: 0, fictionalOnly: true },
        )
      : undefined,
  )
  const drawer = await order()
  await drawer.findByText('Save work log')
  type('Activity', 'Checked sensor')
  type('Diagnostic notes', 'Existing')
  fireEvent.click(screen.getByText('Sensor-based finding (AI-assisted)'))
  click('Run sample')
  await drawer.findByText('Append to diagnostic draft')
  click('Append to diagnostic draft')
  expect(calls.some((c) => c.path.endsWith('work-logs'))).toBe(false)
  click('Save work log')
  await waitFor(() => expect(count('/technician/orders/19/work')).toBe(2))
  expect(count('/technician/orders')).toBe(2)
  expect(calls).toContainEqual({
    path: '/technician/orders/19/work-logs',
    method: 'POST',
    auth: 'Bearer fixture',
    body: {
      activityDescription: 'Checked sensor',
      diagnosticResult: expect.stringMatching(
        /^Existing\nSensor-based finding/,
      ),
    },
  })
})
it.each([400, 403, 409])(
  'FR-17 locks own access and handles %s',
  async (status) => {
    const { calls } = mock('ADMIN', 'PENDING', (c) =>
      c.method === 'PATCH'
        ? response({ error: 'Update denied' }, status)
        : undefined,
    )
    await open('/admin/users')
    click('Edit')
    expect(screen.getByLabelText('Staff role')).toBeDisabled()
    expect(screen.getByLabelText('Account status')).toBeDisabled()
    click('Save employee')
    expect(await screen.findByRole('alert')).toHaveTextContent('Update denied')
    expect(calls).toContainEqual({
      path: '/admin/employees/16',
      method: 'PATCH',
      auth: 'Bearer fixture',
      body: { fullName: staff.fullName },
    })
  },
)
it('FR-17 sends only the self name on success and immediately reads staff again', async () => {
  const { count, calls } = mock('ADMIN')
  await open('/admin/users')
  click('Edit')
  type('Full name', 'Updated name')
  click('Save employee')
  await waitFor(() => expect(count('/admin/employees')).toBe(2))
  expect(calls).toContainEqual({
    path: '/admin/employees/16',
    method: 'PATCH',
    auth: 'Bearer fixture',
    body: { fullName: 'Updated name' },
  })
  expect(screen.queryByRole('dialog')).toBeNull()
})
it('removes a session on an authenticated 401', async () => {
  mock('TECHNICIAN', 'PENDING', (c) =>
    c.method === 'GET' ? response({ error: 'Expired' }, 401) : undefined,
  )
  submit()
  expect(await screen.findByRole('alert')).toHaveTextContent('Session expired')
  expect(screen.queryByRole('navigation')).toBeNull()
})
it('hides sensor tools on pending orders', async () => {
  mock('TECHNICIAN')
  const drawer = await order()
  await drawer.findByText('Service checklist')
  expect(drawer.queryByText('Sensor-based finding (AI-assisted)')).toBeNull()
  expect(drawer.queryByText('Save work log')).toBeNull()
})
it('polls only when visible and prevents late or ongoing reads after logout', async () => {
  vi.useFakeTimers()
  let resolve!: (v: Response) => void,
    hold = false
  const { count } = mock('TECHNICIAN', 'PENDING', (c) =>
    hold && c.method === 'GET'
      ? new Promise<Response>((r) => (resolve = r))
      : undefined,
  )
  const visibility = vi
    .spyOn(document, 'visibilityState', 'get')
    .mockReturnValue('visible')
  submit()
  await act(async () => {})
  const reads = () => count('/technician/orders')
  expect(reads()).toBe(1)
  visibility.mockReturnValue('hidden')
  await act(async () => vi.advanceTimersByTimeAsync(15000))
  expect(reads()).toBe(1)
  visibility.mockReturnValue('visible')
  await act(async () => vi.advanceTimersByTimeAsync(15000))
  expect(reads()).toBe(2)
  hold = true
  await act(async () => {
    fireEvent.focus(window)
  })
  expect(reads()).toBe(3)
  click('Sign Out')
  expect(button('Sign in')).toBeVisible()
  click('Preview Offline Demo')
  await act(async () => {
    resolve(response({ orders: [] }))
    await vi.advanceTimersByTimeAsync(30000)
  })
  expect(screen.getByText('Demo Mode')).toBeInTheDocument()
  expect(screen.getByText(/Yasmin Khaled/)).toBeVisible()
  expect(reads()).toBe(3)
})
it('contains no placeholder or unrelated brand copy', () => {
  for (const f of readdirSync('src', { recursive: true, encoding: 'utf8' }))
    if (/\.(tsx?|css)$/.test(f))
      expect(readFileSync('src/' + f, 'utf8')).not.toMatch(
        /lorem\s+ipsum|drivecare/i,
      )
})

it('exports only filtered order rows without hidden fields', async () => {
  const report = await import('../src/reportExport')
  const download = vi.spyOn(report, 'downloadCsv').mockImplementation(() => {})
  mock('SERVICE_ADVISOR')
  try {
    await open('/orders')
    click('Download CSV')
    const args = download.mock.calls[0]
    expect(args?.[0].rows).toHaveLength(1)
    expect(JSON.stringify(args?.[0])).toContain('SO-19')
    expect(JSON.stringify(args?.[0])).not.toContain('PRIVATE-')
    type('Order status', 'DELIVERED')
    expect(button('Download CSV')).toBeDisabled()
    expect(button('Save as PDF')).toBeDisabled()
  } finally { download.mockRestore() }
})
