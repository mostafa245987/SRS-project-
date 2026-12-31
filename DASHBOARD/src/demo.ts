import {
  car,
  roles,
  sum,
  shop,
  type Role,
  type Api,
  type Employee,
  type Customer,
  type Order,
  type Appointment,
  type Detail,
  type Quote,
  type Status,
} from './domain'
const names = [
  'Nour Adel',
  'Omar Hassan',
  'Salma Youssef',
  'Karim Ali',
  'Mariam Sherif',
  'Hassan Zaki',
  'Laila Samir',
  'Ahmed Magdy',
]
const cars = [
  'Toyota Corolla',
  'Hyundai Elantra',
  'Kia Sportage',
  'Nissan Sunny',
  'Mazda CX-5',
  'Honda Civic',
  'Renault Megane',
  'Peugeot 508',
]
export function identity(role: Role) {
  const i = Object.keys(roles).indexOf(role)
  return {
    role,
    fullName: ['Yasmin Khaled', 'Adam Farid', 'Dina Nabil', names[0]][i],
    username: ['yasmin', 'adam', 'dina', 'nour'][i],
    userId: i + 1,
  }
}
const when = (offset: number, hour = 10) => {
  const d = new Date(shop().slice(0, 10) + 'T00:00:00Z')
  d.setUTCDate(d.getUTCDate() + offset)
  d.setUTCHours(hour - 2)
  return d.toISOString()
}
export function createDemo() {
  const services = [
    'Oil and filter change',
    'Brake inspection',
    'Scheduled maintenance',
    'Battery test',
    'Wheel alignment',
  ].map((name, i) => ({
    name,
    serviceTypeId: i + 1,
    standardPrice: String([650, 350, 1200, 250, 480][i]),
  }))
  const customers: Customer[] = names.map((fullName, i) => ({
    customerId: i + 1,
    fullName,
    phone: '0100000000' + i,
    email: fullName.split(' ')[0].toLowerCase() + '@example.test',
    isActive: i !== 7,
    hasLogin: i % 3 !== 1,
    vehicles: [
      {
        vehicleId: i + 1,
        make: cars[i].split(' ')[0],
        model: cars[i].split(' ')[1],
        modelYear: 2023 - (i % 5),
        plateNumber:
          ['ABC', 'KSL', 'TMR', 'YSD', 'QWN', 'FEM', 'VTS', 'LKR'][i] +
          ' ' +
          (4821 + i * 39),
        currentOdometerKm: 48250 + i * 1147,
      },
    ],
  }))
  const staff: Employee[] = (
    [
      'SERVICE_ADVISOR',
      'TECHNICIAN',
      'ADMIN',
      'TECHNICIAN',
      'SERVICE_ADVISOR',
      'TECHNICIAN',
    ] as Role[]
  ).map((r, i) => {
    const u = identity(r)
    const username = i < 3 ? u.username : ['sara', 'aly', 'ali'][i - 3]
    return {
      ...u,
      employeeId: i + 1,
      userId: i + 1,
      username,
      fullName:
        i < 3
          ? u.fullName
          : ['Sara Mostafa', 'Aly Fathy', 'Ali Mohamed'][i - 3],
      isActive: i !== 5,
      email: username + '@example.test',
    }
  })
  const orders: Order[] = [],
    appointments: Appointment[] = []
  const extras = new Map<number, Detail>()
  const technicians = () =>
    staff.filter((e) => e.role === 'TECHNICIAN' && e.isActive)
  for (let d = 0; d < 60; d++) {
    for (
      let j = 0;
      j < [5, 8, 3, 6, 4, 7, 2, 5, 4, 3, 7, 6, 4, 5][d % 14];
      j++
    ) {
      const i = (j + d * 2) % 7,
        c = customers[i],
        v = c.vehicles[0],
        n = orders.length,
        id = 1840 - n
      const status: Status =
        n < 19
          ? (
              [
                'PENDING',
                'IN_SERVICE',
                'WAITING_FOR_PARTS',
                'COMPLETED',
                'IN_SERVICE',
                'PENDING',
                'IN_SERVICE',
              ] as Status[]
            )[n % 7]
          : n % 17 === 0
            ? 'CANCELLED'
            : n % 4 === 1
              ? 'COMPLETED'
              : 'DELIVERED'
      const order: Order = {
        serviceOrderId: id,
        orderNumber: 'SO-' + new Date(when(-d)).getUTCFullYear() + '-' + id,
        status,
        vehicleId: v.vehicleId,
        vehicleName: car(v),
        plateNumber: v.plateNumber,
        customerName: c.fullName,
        receivedAt: when(-d, 9 + j),
        estimatedCompletion: when(2 - d, 14 + (j % 4)),
        reportedProblem: services[n % 5].name,
        assignedTechnician: technicians()[n % 3 === 2 ? 1 : 0],
        allowedNextStatuses:
          status === 'PENDING' && n !== 0 ? ['IN_SERVICE'] : [],
      }
      const service = services[n % 5]
      const estimate: Quote = {
        items: [
          {
            lineType: 'SERVICE',
            description: service.name,
            quantity: '1',
            unitPrice: service.standardPrice,
            serviceTypeId: service.serviceTypeId,
          },
        ],
        versionNumber: 1,
        versionHash: 'offline',
        total: service.standardPrice,
        currency: 'EGP',
        currentDecision: n === 0 ? undefined : { decision: 'APPROVED' },
      }
      orders.push(order)
      extras.set(id, {
        order,
        estimate,
        items: [
          { itemId: 1, serviceName: service.name, workStatus: 'PLANNED' },
        ],
        workLogs: [],
      })
    }
  }
  for (let d = -58; d <= 17; d++) {
    for (let j = 0; j < [3, 4, 1, 5, 2, 3, 0, 4, 2][(d + 63) % 9]; j++) {
      const i = (Math.abs(d) + j) % 7,
        c = customers[i],
        v = c.vehicles[0],
        id = 800 + appointments.length
      appointments.push({
        appointmentId: id,
        appointmentNumber: 'APT-' + id,
        vehicleId: v.vehicleId,
        plateNumber: v.plateNumber,
        customerName: c.fullName,
        vehicleName: car(v),
        status: d < 0 ? 'ARRIVED' : 'BOOKED',
        requestedDatetime: when(d, 9 + j * 2),
        problemDescription: services[j].name,
        requestedServices: [services[j]],
      })
    }
  }
  return (role: Role): Api =>
    async (path, method = 'GET', body: any = {}) => {
      const parts = path.split('/'),
        id = Number(parts[2] === 'orders' ? parts[3] : parts[2]),
        detail = extras.get(id),
        order = detail?.order
      const copy = structuredClone
      if (path === '/appointments') {
        if (method === 'GET')
          return copy({
            appointments: appointments.filter(
              (a) => role !== 'CUSTOMER' || a.vehicleId === 1,
            ),
          })
        const c = customers.find(
            (c) => c.vehicles[0].vehicleId === body.vehicleId,
          )!,
          v = c.vehicles[0]
        appointments.unshift({
          ...body,
          appointmentId: appointments.length + 801,
          appointmentNumber: 'APT-' + (appointments.length + 801),
          requestedServices: services.filter((s) =>
            body.serviceTypeIds.includes(s.serviceTypeId),
          ),
          customerName: c.fullName,
          vehicleName: car(v),
          plateNumber: v.plateNumber,
          status: 'BOOKED',
        })
        return {}
      }
      if (path === '/service-types') return { serviceTypes: services }
      if (path === '/advisor/orders') return copy({ orders })
      if (path === '/advisor/technicians')
        return copy({ technicians: technicians() })
      if (path === '/advisor/intake-options')
        return copy({ customers: customers.filter((c) => c.isActive) })
      if (path.startsWith('/advisor/customers?')) {
        const q = new URLSearchParams(path.split('?')[1]).get('q') || ''
        return copy({
          customers: customers.filter((c) =>
            JSON.stringify(c).toLowerCase().includes(q.toLowerCase()),
          ),
        })
      }
      if (path.startsWith('/advisor/customers/')) {
        const c = customers.find((c) => c.customerId === Number(parts[3]))!
        if (path.endsWith('deactivate')) c.isActive = false
        else if (path.endsWith('activation-token'))
          return { activationToken: 'Offline preview only. No code issued.' }
        else Object.assign(c, body)
        return {}
      }
      if (path === '/customer/vehicles')
        return copy({ vehicles: customers[0].vehicles })
      if (path.endsWith('/history'))
        return copy({
          vehicle: customers[id - 1].vehicles[0],
          currency: 'EGP',
          history: orders
            .filter((o) => o.vehicleId === id)
            .map((o) => ({
              ...o,
              odometerInKm: customers[id - 1].vehicles[0].currentOdometerKm,
              services: extras
                .get(o.serviceOrderId)
                ?.items?.map((i) => ({ name: i.serviceName, quantity: '1' })),
            })),
        })
      if (path === '/admin/overview')
        return copy({
          statusCounts: sum(orders),
          overdueOrders: orders.filter(
            (o) =>
              ['PENDING', 'IN_SERVICE', 'WAITING_FOR_PARTS'].includes(
                o.status,
              ) && new Date(o.estimatedCompletion!) < new Date(),
          ),
          lowStockParts: [],
        })
      if (path.startsWith('/admin/employees')) {
        if (method === 'GET') return copy({ employees: staff })
        if (method === 'POST') {
          const { fullName, username, email, role } = body
          staff.push({
            fullName,
            username,
            email,
            role,
            userId: staff.length + 1,
            employeeId: staff.length + 1,
            isActive: true,
          })
        } else
          Object.assign(
            staff.find((e) => e.employeeId === Number(parts[3]))!,
            body,
          )
        return {}
      }
      if (path === '/technician/orders')
        return copy({
          orders: orders
            .filter((o) => o.assignedTechnician?.employeeId === 2)
            .map((o) => ({
              ...o,
              customerName: undefined,
              receivedAt: undefined,
              assignedTechnician: undefined,
            })),
        })
      if (!order || !detail) throw Error('Order unavailable')
      if (path.endsWith('/details'))
        return copy({
          order: {
            serviceOrderId: id,
            status: order.status,
            vehicle: customers[order.vehicleId! - 1].vehicles[0],
            estimatedCompletion: order.estimatedCompletion,
            cancellationReason: order.cancellationReason,
          },
          estimate: detail.estimate,
        })
      if (path.endsWith('/invoice'))
        return {
          invoice: {
            serviceOrderId: id,
            invoiceNumber: 'INV-' + id,
            paymentStatus:
              order.status === 'DELIVERED' || id % 2 === 1 ? 'PAID' : 'UNPAID',
            remainingBalance:
              order.status === 'DELIVERED' || id % 2 === 1
                ? '0.00'
                : detail.estimate?.total,
            currency: 'EGP',
            totalAmount: detail.estimate?.total,
            lines: detail.estimate?.items,
          },
        }
      if (path.endsWith('/work'))
        return copy({
          order: {
            ...order,
            customerName: undefined,
            assignedTechnician: undefined,
            receivedAt: undefined,
            canEditWork: order.status === 'IN_SERVICE',
          },
          items: detail.items,
          workLogs: detail.workLogs,
        })
      if (path.endsWith('/demo'))
        return method === 'GET'
          ? {
              fictionalOnly: true,
              fixtures: [{ id: 'Sample A', readings: {} }],
            }
          : path.includes('obd-')
            ? { fictionalOnly: true, codes: ['P0300'], scores: [1] }
            : { fictionalOnly: true, classId: 0, scores: [1, 0, 0, 0] }
      if (path.endsWith('/cancel')) {
        order.status = 'CANCELLED'
        order.cancellationReason = body.reason
      } else if (path.endsWith('/estimated-completion'))
        order.estimatedCompletion = body.estimatedCompletion
      else if (path.endsWith('/assignment'))
        order.assignedTechnician = staff.find(
          (s) => s.employeeId === body.technicianId,
        )
      else if (path.endsWith('/status') || path.endsWith('/resume'))
        order.status = 'IN_SERVICE'
      else if (path.endsWith('/deliver')) order.status = 'DELIVERED'
      else if (path.endsWith('/complete')) order.status = 'COMPLETED'
      else if (path.endsWith('/work-logs')) detail.workLogs!.unshift(body)
      else if (path.includes('/items/')) Object.assign(detail.items![0], body)
      else if (path.endsWith('/estimate')) {
        detail.estimate = {
          ...body,
          versionHash: 'offline',
          versionNumber: body.expectedVersionNumber + 1,
          total: body.items
            .reduce(
              (a: number, l: any) =>
                a + Number(l.quantity) * Number(l.unitPrice),
              0,
            )
            .toFixed(2),
          currency: 'EGP',
        }
        order.allowedNextStatuses = []
      } else if (path.endsWith('/decision')) {
        detail.estimate!.currentDecision = { decision: body.decision }
        order.allowedNextStatuses =
          body.decision === 'APPROVED' ? ['IN_SERVICE'] : []
      } else throw Error('Unavailable in preview')
      return {}
    }
}
