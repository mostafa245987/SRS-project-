import {
  car,
  empty,
  roles,
  sum,
  type Api,
  type Role,
  type Path,
  type User,
  type Vehicle,
  type Order,
  type Quote,
  type Detail,
  type Line,
  type Customer,
} from './domain'
const base = (import.meta.env.VITE_API_BASE_URL || '')
  .trim()
  .replace(/\/+$/, '')
export class Failure extends Error {
  constructor(
    message: string,
    public status: number,
  ) {
    super(message)
  }
}
const unavailable = 'Could not connect to AutoCare. Check the server and retry.'
export function live(token = '', expired?: () => void): Api {
  return async (path, method = 'GET', body, signal) => {
    if (
      base &&
      !/^https:\/\/[^\s/?#@]+$|^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(
        base,
      )
    )
      throw new Error('Invalid API origin. Use HTTPS or local development.')
    const timeout = AbortSignal.timeout(15000)
    let response: Response
    try {
      response = await fetch(base + '/api/v1' + path, {
        method,
        headers: {
          Accept: 'application/json',
          ...(body ? { 'Content-Type': 'application/json' } : {}),
          ...(token ? { Authorization: 'Bearer ' + token } : {}),
        },
        body: body ? JSON.stringify(body) : undefined,
        cache: 'no-store',
        credentials: 'omit',
        redirect: 'error',
        signal: signal ? AbortSignal.any([timeout, signal]) : timeout,
      })
    } catch {
      throw new Failure(unavailable, 0)
    }
    if (response.status === 401 && token) expired?.()
    const json = await response.json().catch(() => null)
    if (!response.ok)
      throw new Failure(
        response.status >= 500
          ? unavailable
          : typeof json?.error === 'string'
            ? json.error
            : response.status === 403
              ? 'Access denied. Check your permissions.'
              : 'Request rejected. Sync and retry.',
        response.status,
      )
    if (!json || typeof json !== 'object') throw new Failure(unavailable, 502)
    return json
  }
}
export async function login(
  username: string,
  password: string,
  signal: AbortSignal,
): Promise<{ user: User; token: string }> {
  const result = await live()(
    '/auth/login',
    'POST',
    { username: username.trim(), password },
    signal,
  )
  const u = result.user
  if (
    typeof result.token !== 'string' ||
    !result.token.trim() ||
    !u ||
    !Number.isSafeInteger(u.userId) ||
    !Object.hasOwn(roles, u.role) ||
    typeof u.fullName !== 'string' ||
    typeof u.username !== 'string'
  )
    throw new Error('Invalid sign-in response. Check the API and retry.')
  return { user: u, token: result.token }
}
// Project only the public fields used on the customer route.
function line(l: Line): Line {
  return {
    lineType: l.lineType,
    description: l.description,
    quantity: l.quantity,
    serviceTypeId: l.serviceTypeId,
    serviceOrderItemId: l.serviceOrderItemId,
    unitPrice: l.unitPrice,
    lineTotal: l.lineTotal,
  }
}
export function historyRows(payload: {
  history: Order[]
  vehicle: Vehicle
  currency?: string
}): Order[] {
  const v = payload.vehicle
  return payload.history.map((o) => ({
    serviceOrderId: o.serviceOrderId,
    orderNumber: o.orderNumber,
    status: o.status,
    receivedAt: o.receivedAt,
    vehicleId: v.vehicleId,
    vehicleName: car(v),
    plateNumber: v.plateNumber,
    odometerInKm: o.odometerInKm,
    hasInvoice: o.hasInvoice,
    invoicePaymentStatus: o.invoicePaymentStatus,
    finalCost: o.finalCost,
    currency: payload.currency,
    services: o.services?.map(({ name, quantity }) => ({ name, quantity })),
    parts: o.parts?.map(({ name, quantityUsed }) => ({ name, quantityUsed })),
  }))
}
export async function loadData(
  api: Api,
  role: Role,
  page: Path,
  signal: AbortSignal,
) {
  const get = (path: string) => api(path, 'GET', undefined, signal)
  const data = empty()
  // Only poll the resources the current page can use.
  if (page === '/admin/users' && role === 'ADMIN') {
    data.staff = (await get('/admin/employees')).employees
    return data
  }
  if (page === '/customers' && role === 'SERVICE_ADVISOR') {
    data.customers = (
      await get('/advisor/customers?includeInactive=true')
    ).customers
    return data
  }
  if (role === 'ADMIN') {
    const [overview, team] = await Promise.all([
      get('/admin/overview'),
      get('/admin/employees'),
    ])
    data.staff = team.employees
    data.orders = overview.overdueOrders
    data.counts = { ...data.counts, ...overview.statusCounts }
    data.lowStock = overview.lowStockParts.length
    return data
  }
  if (role === 'TECHNICIAN') {
    data.orders = (await get('/technician/orders')).orders
  } else {
    if (page === '/appointments') {
      const [a, s, v] = await Promise.all([
        get('/appointments'),
        get('/service-types'),
        get(
          role === 'SERVICE_ADVISOR'
            ? '/advisor/intake-options'
            : '/customer/vehicles',
        ),
      ])
      data.appointments = a.appointments
      data.services = s.serviceTypes
      data.vehicles =
        role === 'SERVICE_ADVISOR'
          ? v.customers.flatMap((c: Customer) =>
              c.vehicles.map((v) => ({ ...v, customerName: c.fullName })),
            )
          : v.vehicles
      return data
    }
    if (page === '/')
      data.appointments = (await get('/appointments')).appointments
    if (role === 'SERVICE_ADVISOR') {
      data.orders = (await get('/advisor/orders')).orders
      if (page === '/orders') {
        const [tech, s] = await Promise.all([
          get('/advisor/technicians'),
          get('/service-types'),
        ])
        data.technicians = tech.technicians
        data.services = s.serviceTypes
      }
    } else {
      const vehicles: Vehicle[] = (await get('/customer/vehicles')).vehicles
      data.vehicles = vehicles.map((v) => ({
        vehicleId: v.vehicleId,
        plateNumber: v.plateNumber,
        make: v.make,
        model: v.model,
        modelYear: v.modelYear,
        currentOdometerKm: v.currentOdometerKm,
      }))
      data.orders = (
        await Promise.all(
          data.vehicles.map(async (v) =>
            historyRows(await get('/vehicles/' + v.vehicleId + '/history')),
          ),
        )
      )
        .flat()
        .sort((a, b) => (b.receivedAt || '').localeCompare(a.receivedAt || ''))
    }
  }
  data.counts = sum(data.orders)
  return data
}
export async function loadDetail(
  api: Api,
  role: Role,
  row: Order,
  signal: AbortSignal,
): Promise<Detail> {
  const id = row.serviceOrderId,
    tech = role === 'TECHNICIAN'
  const path = '/service-orders/' + id
  const res = await api(
    tech ? '/technician/orders/' + id + '/work' : path + '/details',
    'GET',
    undefined,
    signal,
  )
  const o = res.order
  if (o?.serviceOrderId !== id)
    throw new Error('Order mismatch. Sync and retry.')
  if (tech)
    return {
      order: { ...row, ...o },
      items: res.items,
      workLogs: res.workLogs,
      canEditWork: o.canEditWork && o.status === 'IN_SERVICE',
    }
  const q: Quote = res.estimate
  const estimate = q
    ? {
        versionNumber: q.versionNumber,
        versionHash: q.versionHash,
        currency: q.currency,
        total: q.total,
        items: q.items.map(line),
        customerNotes: q.customerNotes,
        editable: q.editable,
        editBlockedReason: q.editBlockedReason,
        currentDecision: q.currentDecision
          ? { decision: q.currentDecision.decision }
          : undefined,
      }
    : undefined
  const detail: Detail = {
    order: {
      ...row,
      status: o.status,
      plateNumber: o.vehicle.plateNumber,
      vehicleName: car(o.vehicle),
      estimatedCompletion: o.estimatedCompletion,
      statusSummary: o.statusSummary,
      cancellationReason: o.cancellationReason,
    },
    estimate,
  }
  if (['COMPLETED', 'DELIVERED'].includes(o.status)) {
    try {
      const { invoice: i } = await api(
        path + '/invoice',
        'GET',
        undefined,
        signal,
      )
      if (i.serviceOrderId === id)
        detail.invoice = {
          invoiceNumber: i.invoiceNumber,
          paymentStatus: i.paymentStatus,
          remainingBalance: i.remainingBalance,
          totalAmount: i.totalAmount,
          currency: i.currency,
          lines: (i.lines || []).map(line),
        }
    } catch (e) {
      if (!(e instanceof Failure && e.status === 404)) throw e
    }
  }
  return detail
}
