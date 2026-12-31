export const roles = {
  SERVICE_ADVISOR: 'Advisor',
  TECHNICIAN: 'Technician',
  ADMIN: 'Admin',
  CUSTOMER: 'Customer',
} as const
export type Role = keyof typeof roles
export const states = {
  PENDING: 'Pending',
  IN_SERVICE: 'In service',
  WAITING_FOR_PARTS: 'Waiting for parts',
  COMPLETED: 'Completed',
  DELIVERED: 'Delivered',
  CANCELLED: 'Cancelled',
}
export type Status = keyof typeof states
export const statuses = Object.keys(states) as Status[]
export const pages = {
  '/': 'Overview',
  '/orders': 'Service Orders',
  '/appointments': 'Appointments',
  '/customers': 'Customers',
  '/admin/users': 'Staff & Roles',
} as const
export type Path = keyof typeof pages
export const access: Record<Role, Path[]> = {
  SERVICE_ADVISOR: ['/', '/orders', '/appointments', '/customers'],
  TECHNICIAN: ['/', '/orders'],
  ADMIN: ['/', '/admin/users'],
  CUSTOMER: ['/', '/orders', '/appointments'],
}
export type User = {
  userId: number
  role: Role
  fullName: string
  username: string
}
export type Employee = User & {
  employeeId: number
  email: string
  isActive: boolean
  specialty?: string
  phone?: string
}
export type Vehicle = {
  vehicleId: number
  plateNumber: string
  make: string
  model: string
  modelYear: number
  currentOdometerKm: number
  isActive?: boolean
  customerName?: string
}
export type Customer = {
  customerId: number
  fullName: string
  phone: string
  email?: string
  address?: string
  isActive: boolean
  hasLogin: boolean
  vehicles: Vehicle[]
}
export type Service = {
  serviceTypeId: number
  name: string
  standardPrice: string
}
export type Line = {
  lineType: 'SERVICE' | 'PART'
  serviceTypeId?: number
  serviceOrderItemId?: number
  description: string
  quantity: string
  unitPrice: string
  lineTotal?: string
}
export type Quote = {
  items: Line[]
  versionNumber: number
  versionHash: string
  currency: string
  total: string
  currentDecision?: { decision: string }
  customerNotes?: string
  editable?: boolean
  editBlockedReason?: string
}
export type Order = {
  serviceOrderId: number
  orderNumber: string
  status: Status
  plateNumber: string
  vehicleName: string
  customerName?: string
  vehicleId?: number
  receivedAt?: string
  estimatedCompletion?: string
  reportedProblem?: string
  assignedTechnician?: { employeeId: number; fullName: string }
  allowedNextStatuses?: string[]
  statusSummary?: string
  cancellationReason?: string
  finalCost?: string
  hasInvoice?: boolean
  invoicePaymentStatus?: string
  odometerInKm?: number
  services?: { name: string; quantity: string }[]
  parts?: { name: string; quantityUsed: number }[]
  currency?: string
}
export type Appointment = {
  appointmentId: number
  appointmentNumber: string
  requestedDatetime: string
  status: string
  vehicleId: number
  vehicleName: string
  plateNumber: string
  customerName: string
  problemDescription: string
  requestedServices: { name: string }[]
}
export type WorkItem = {
  itemId: number
  serviceName: string
  workStatus: string
  workNotes?: string
  laborMinutes?: number
}
export type WorkLog = { activityDescription: string; diagnosticResult?: string }
export type Detail = {
  order: Order
  estimate?: Quote
  items?: WorkItem[]
  workLogs?: WorkLog[]
  invoice?: {
    invoiceNumber: string
    paymentStatus: string
    remainingBalance?: string
    totalAmount: string
    currency: string
    lines: Line[]
  }
  canEditWork?: boolean
}
export type Data = {
  orders: Order[]
  appointments: Appointment[]
  vehicles: Vehicle[]
  customers: Customer[]
  services: Service[]
  technicians: { employeeId: number; fullName: string }[]
  staff: Employee[]
  counts: Record<Status, number>
  lowStock: number
}
export type Api = (
  path: string,
  method?: string,
  body?: unknown,
  signal?: AbortSignal,
) => Promise<any>
export const staffRoles: Role[] = ['SERVICE_ADVISOR', 'TECHNICIAN', 'ADMIN']
export const label = (value: string) =>
  value
    .toLowerCase()
    .replaceAll('_', ' ')
    .replace(/^./, (c) => c.toUpperCase())
export const car = (v: Vehicle) =>
  [v.modelYear, v.make, v.model].filter(Boolean).join(' ')
export const sum = (orders: Order[]) =>
  Object.fromEntries(
    statuses.map((s) => [s, orders.filter((o) => o.status === s).length]),
  ) as Data['counts']
export const empty = (): Data => ({
  orders: [],
  appointments: [],
  customers: [],
  vehicles: [],
  services: [],
  staff: [],
  technicians: [],
  lowStock: 0,
  counts: sum([]),
})
// The Flutter workshop clock uses a fixed +120 minute offset.
export const shop = (date = new Date()) =>
  new Date(date.getTime() + 7200000).toISOString().slice(0, 16)
export const day = (value?: string | Date) =>
  value ? shop(new Date(value)).slice(0, 10) : ''
export const dateTime = (value?: string) =>
  value
    ? new Date(value).toLocaleString('en-GB', {
        month: 'short',
        day: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
        timeZone: 'Etc/GMT-2',
      })
    : 'Not set'
export const iso = (value: string) =>
  new Date(value + ':00+02:00').toISOString()
export const err = (e: unknown) =>
  e instanceof Error
    ? e.message
    : 'Unable to complete this request. Please try again.'
