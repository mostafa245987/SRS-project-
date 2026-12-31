import ReportActions from './ReportActions'
import { useState, useEffect } from 'react'
import { Plus, CalendarDays, ShieldCheck } from 'lucide-react'
import {
  car,
  shop,
  iso,
  label,
  dateTime,
  roles,
  staffRoles,
  type Customer,
  type Employee,
  type Role,
  type Vehicle,
} from './domain'
import { historyRows } from './api'
import {
  useApp,
  Grid,
  Filter,
  Drawer,
  Form,
  get,
  More,
  Avatar,
  Load,
  Badge,
  useResource,
} from './ui'

function Active({ value }: { value: boolean }) {
  return (
    <span className={'badge ' + (value ? 'COMPLETED' : 'CANCELLED')}>
      {value ? 'Active' : 'Inactive'}
    </span>
  )
}
export function Appointments() {
  const { data, write } = useApp()
  const [create, setCreate] = useState(false),
    [q, search] = useState(''),
    [view, filter] = useState('BOOKED')
  const rows = data.appointments
    .filter(
      (a) =>
        (!view || a.status === view) &&
        [a.appointmentNumber, a.customerName, a.vehicleName, a.plateNumber]
          .join(' ')
          .toLowerCase()
          .includes(q.trim().toLowerCase()),
    )
    .sort((a, b) => a.requestedDatetime.localeCompare(b.requestedDatetime))
  const [chosen, setChosen] = useState<number>()
  const selected = rows.find((a) => a.appointmentId === chosen)
  return (
    <section className="panel listing">
      <Filter
        value={q}
        onChange={search}
        placeholder="Find a booking, customer or vehicle"
      >
        <select
          aria-label="Booking status"
          value={view}
          onChange={(e) => filter(e.target.value)}
        >
          <option value="">All bookings</option>
          {Array.from(
            new Set(['BOOKED', ...data.appointments.map((a) => a.status)]),
          ).map((s) => (
            <option key={s} value={s}>
              {label(s)}
            </option>
          ))}
        </select>
        <button className="gold" onClick={() => setCreate(true)}>
          <Plus size={18} />
          New appointment
        </button>
      </Filter>
      <ReportActions report={{
        title: 'Appointments',
        columns: ['Appointment', 'Customer', 'Vehicle', 'Time (UTC+02)', 'Status', 'Services'],
        rows: rows.map((a) => [a.appointmentNumber, a.customerName, [a.vehicleName, a.plateNumber].filter(Boolean).join(' / '), dateTime(a.requestedDatetime), label(a.status), a.requestedServices.map((s) => s.name).join(', ')]),
      }} />
      <Grid
        count={rows.length}
        head={[
          'Appointment',
          'Customer',
          'Vehicle',
          'Time (UTC+02)',
          'Status',
          'Services',
        ]}
        empty={
          q
            ? 'No bookings match this search.'
            : 'No bookings here. Choose another status or book a visit.'
        }
      >
        {rows.map((a) => (
          <tr key={a.appointmentId} onClick={() => setChosen(a.appointmentId)}>
            <td>
              <button className="link">{a.appointmentNumber}</button>
            </td>
            <td>{a.customerName}</td>
            <td>
              <div>
                {a.vehicleName}
                <small>{a.plateNumber}</small>
              </div>
            </td>
            <td>{dateTime(a.requestedDatetime)}</td>
            <td>
              <span className="badge">{label(a.status)}</span>
            </td>
            <td>{a.requestedServices.map((s) => s.name).join(', ')}</td>
          </tr>
        ))}
      </Grid>
      {selected && (
        <Drawer
          title={selected.appointmentNumber}
          close={() => setChosen(undefined)}
        >
          <h3>{selected.customerName}</h3>
          <p>
            {selected.vehicleName} · {selected.plateNumber}
          </p>
          <p>{dateTime(selected.requestedDatetime)} · UTC+02:00</p>
          <h3>Requested services</h3>
          {selected.requestedServices.map((s) => (
            <p key={s.name}>{s.name}</p>
          ))}
          <h3>Reported issue</h3>
          <p>{selected.problemDescription}</p>
        </Drawer>
      )}
      {create && (
        <Drawer title="New appointment" close={() => setCreate(false)}>
          {!data.vehicles.length || !data.services.length ? (
            <p>
              Booking requires an active vehicle and service. Contact the
              service desk.
            </p>
          ) : (
            <Form
              submit={async (f) => {
                const serviceTypeIds = f.getAll('service').map(Number)
                if (!serviceTypeIds.length)
                  throw Error('Choose at least one service.')
                await write(
                  '/appointments',
                  'POST',
                  {
                    vehicleId: +get(f, 'vehicle'),
                    serviceTypeIds,
                    requestedDatetime: iso(get(f, 'date')),
                    problemDescription: get(f, 'problem'),
                  },
                  'Appointment booked',
                )
                setCreate(false)
                search('')
                filter('BOOKED')
              }}
            >
              <label>
                Vehicle
                <select name="vehicle" required defaultValue="">
                  <option value="" disabled>
                    Choose a vehicle
                  </option>
                  {data.vehicles.map((v) => (
                    <option key={v.vehicleId} value={v.vehicleId}>
                      {v.plateNumber} · {car(v)} {v.customerName}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                Workshop time (UTC+02:00)
                <input
                  type="datetime-local"
                  name="date"
                  required
                  min={shop()}
                />
              </label>
              <div>
                <h3>Requested services</h3>
                {data.services.map((s) => (
                  <label className="choice" key={s.serviceTypeId}>
                    <input
                      type="checkbox"
                      name="service"
                      value={s.serviceTypeId}
                    />
                    {s.name}
                  </label>
                ))}
              </div>
              <label>
                Problem description
                <textarea required maxLength={2000} name="problem" />
              </label>
              <button className="gold">
                <CalendarDays size={16} />
                Book appointment
              </button>
            </Form>
          )}
        </Drawer>
      )}
    </section>
  )
}
function History({ v }: { v: Vehicle }) {
  const s = useApp(),
    p = '/vehicles/' + v.vehicleId + '/history'
  const result = useResource(s, p, s.revision, async (signal) =>
    historyRows(await s.api(p, 'GET', undefined, signal)),
  )
  return (
    <div>
      <Load error={result.error} loading={!result.value} />
      {result.value?.map((o) => (
        <div className="line" key={o.serviceOrderId}>
          <div>
            <b>{o.orderNumber}</b>
            <small>
              {dateTime(o.receivedAt)} · {o.odometerInKm} km
            </small>
            {o.services?.map((l, i) => (
              <small key={'s' + i}>
                {l.name} × {l.quantity}
              </small>
            ))}
            {o.parts?.map((l, i) => (
              <small key={'p' + i}>
                {l.name} × {l.quantityUsed}
              </small>
            ))}
            {o.finalCost && (
              <small>
                {o.currency} {o.finalCost} · {o.invoicePaymentStatus}
              </small>
            )}
          </div>
          <Badge status={o.status} />
        </div>
      ))}
      {result.value?.length === 0 && <p>No recorded service visits.</p>}
    </div>
  )
}
function CustomerProfile({
  initial,
  close,
}: {
  initial: Customer
  close: () => void
}) {
  const { write } = useApp()
  const [action, setAction] = useState(''),
    [code, setCode] = useState(''),
    [until, setUntil] = useState('')
  const [v, vehicle] = useState<Vehicle>()
  const base = '/advisor/customers/' + initial.customerId
  return (
    <Drawer title={initial.fullName} close={close}>
      <div className="spread">
        <Active value={initial.isActive} />
        <span>
          {initial.hasLogin ? 'Account registered' : 'No linked account'}
        </span>
      </div>
      <Form
        submit={async (f) => {
          await write(
            base,
            'PATCH',
            Object.fromEntries(
              ['fullName', 'phone', 'email', 'address'].map((k) => [
                k,
                get(f, k),
              ]),
            ),
            'Customer updated',
          )
          close()
        }}
      >
        <label>
          Full name
          <input name="fullName" required defaultValue={initial.fullName} />
        </label>
        <label>
          Phone
          <input
            type="tel"
            name="phone"
            required
            defaultValue={initial.phone}
          />
        </label>
        <label>
          Email
          <input name="email" type="email" defaultValue={initial.email} />
        </label>
        <label>
          Address
          <input name="address" defaultValue={initial.address} />
        </label>
        <button className="gold">Save customer</button>
      </Form>
      <h3>Vehicles & service history</h3>
      {!initial.vehicles.length && <p>No vehicles registered.</p>}
      {initial.vehicles.map((item) => (
        <button
          className="line"
          key={item.vehicleId}
          onClick={() => vehicle(item)}
        >
          {car(item)} · {item.plateNumber}
          <span>History</span>
        </button>
      ))}
      {v && <History v={v} />}
      {initial.isActive && (
        <>
          <h3>Account access</h3>
          {!action ? (
            <div className="inline">
              {!initial.hasLogin && (
                <button onClick={() => setAction('activation-token')}>
                  Issue activation code
                </button>
              )}
              <button
                className="danger"
                onClick={() => setAction('deactivate')}
              >
                Deactivate
              </button>
            </div>
          ) : (
            <Form
              submit={async () => {
                const r = await write(
                  base + '/' + action,
                  'POST',
                  {},
                  action === 'deactivate'
                    ? 'Customer deactivated'
                    : 'Activation request processed',
                )
                if (action === 'deactivate') close()
                else {
                  setCode(r.activationToken)
                  setUntil(r.expiresAt)
                  setAction('')
                }
              }}
            >
              <p>
                {action === 'deactivate'
                  ? 'Deactivate this customer and block their access?'
                  : 'Issue a new activation code? Share it privately with the verified owner. They finish activation in AutoCare.'}
              </p>
              <div className="inline">
                <button type="button" onClick={() => setAction('')}>
                  Go back
                </button>
                <button className="gold">
                  Confirm {action === 'deactivate' ? 'deactivation' : 'issue'}
                </button>
              </div>
            </Form>
          )}
          {code && (
            <div className="notice">
              <strong>{code}</strong>
              {until && <small>Expires {dateTime(until)} UTC+02</small>}
              <button onClick={() => setCode('')}>Hide</button>
            </div>
          )}
        </>
      )}
    </Drawer>
  )
}
export function Customers() {
  const s = useApp(),
    [q, search] = useState(''),
    [term, setTerm] = useState(''),
    [selected, select] = useState<Customer>(),
    [status, setStatus] = useState('')
  useEffect(() => {
    const t = setTimeout(() => setTerm(q.trim()), 300)
    return () => clearTimeout(t)
  }, [q])
  const result = useResource<Customer[]>(
    s,
    term,
    s.revision,
    async (signal) =>
      (
        await s.api(
          '/advisor/customers?includeInactive=true&q=' +
            encodeURIComponent(term),
          'GET',
          undefined,
          signal,
        )
      ).customers,
  )
  const rows = (term ? result.value || [] : s.data.customers).filter(
    (c) => !status || String(c.isActive) === status,
  )
  return (
    <section className="panel listing">
      <Filter
        placeholder="Name, phone, email, plate or order ID"
        value={q}
        onChange={search}
      >
        <select
          aria-label="Customer status"
          value={status}
          onChange={(e) => setStatus(e.target.value)}
        >
          <option value="">All customers</option>
          <option value="true">Active</option>
          <option value="false">Inactive</option>
        </select>
      </Filter>
      {term && <Load error={result.error} loading={result.loading} />}
      <ReportActions report={{
        title: 'Customers',
        columns: ['Customer', 'Vehicles', 'Access', 'Status'],
        rows: term && (result.loading || result.error) ? [] : rows.map((c) => [c.fullName, c.vehicles.map((v) => v.plateNumber).join(', ') || 'None', c.hasLogin ? 'Registered' : 'No login', c.isActive ? 'Active' : 'Inactive']),
      }} />
      <Grid
        head={['Customer', 'Phone', 'Vehicles', 'Access', 'Status', 'Profile']}
        count={rows.length}
      >
        {rows.map((c) => (
          <tr key={c.customerId} onClick={() => select(c)}>
            <td>
              <div className="person">
                <Avatar name={c.fullName} />
                <div>
                  {c.fullName}
                  <small>{c.email}</small>
                </div>
              </div>
            </td>
            <td>{c.phone}</td>
            <td>{c.vehicles.map((v) => v.plateNumber).join(', ') || 'None'}</td>
            <td>{c.hasLogin ? 'Registered' : 'No login'}</td>
            <td>
              <Active value={c.isActive} />
            </td>
            <td>
              <More label="View" onClick={() => select(c)} />
            </td>
          </tr>
        ))}
      </Grid>
      {selected && (
        <CustomerProfile
          initial={
            rows.find((c) => c.customerId === selected.customerId) || selected
          }
          close={() => select(undefined)}
        />
      )}
    </section>
  )
}
function StaffEditor({
  employee: e,
  close,
}: {
  employee?: Employee
  close: () => void
}) {
  const { write, user, demo } = useApp(),
    self = e?.userId === user.userId
  return (
    <Drawer title={e ? 'Edit employee' : 'New employee'} close={close}>
      {self && (
        <div className="notice">
          <ShieldCheck /> Your own role and access are locked.
        </div>
      )}
      <Form
        submit={async (f) => {
          const fullName = get(f, 'fullName'),
            role = get(f, 'role') as Role,
            isActive = get(f, 'active') === 'yes'
          if (e)
            await write(
              '/admin/employees/' + e.employeeId,
              'PATCH',
              self ? { fullName } : { fullName, role, isActive },
              'Employee updated',
            )
          else
            await write(
              '/admin/employees',
              'POST',
              {
                fullName,
                role,
                email: get(f, 'email'),
                username: get(f, 'username'),
                password: f.get('password'),
              },
              'Employee created',
            )
          close()
        }}
      >
        <label>
          Full name
          <input
            name="fullName"
            required
            maxLength={100}
            defaultValue={e?.fullName}
          />
        </label>
        {!e && (
          <>
            <label>
              Email
              <input name="email" type="email" required maxLength={150} />
            </label>
            <label>
              Username
              <input
                name="username"
                required
                minLength={3}
                maxLength={50}
                autoComplete="off"
              />
            </label>
            <label>
              {demo ? 'Sample password' : 'Initial password'}
              <input
                type="password"
                name="password"
                required
                minLength={8}
                maxLength={128}
                autoComplete="new-password"
              />
            </label>
          </>
        )}
        <label>
          Staff role
          <select
            name="role"
            disabled={self}
            defaultValue={e?.role || 'TECHNICIAN'}
          >
            {staffRoles.map((r) => (
              <option key={r} value={r}>
                {roles[r]}
              </option>
            ))}
          </select>
        </label>
        {e && (
          <label>
            Account status
            <select
              name="active"
              disabled={self}
              defaultValue={e.isActive ? 'yes' : 'no'}
            >
              <option value="yes">Active</option>
              <option value="no">Inactive</option>
            </select>
          </label>
        )}
        <button className="gold">
          {e ? 'Save employee' : 'Create employee'}
        </button>
      </Form>
    </Drawer>
  )
}
export function Staff() {
  const { data, user } = useApp(),
    [q, search] = useState(''),
    [role, filter] = useState(''),
    [active, status] = useState('')
  const [edit, setEdit] = useState<Employee | null>()
  const rows = data.staff.filter(
    (e) =>
      (!active || String(e.isActive) === active) &&
      (!role || e.role === role) &&
      [e.username, e.fullName, e.email]
        .join(' ')
        .toLowerCase()
        .includes(q.toLowerCase()),
  )
  return (
    <section className="panel listing">
      <Filter placeholder="Find staff" value={q} onChange={search}>
        <select
          aria-label="Filter by role"
          value={role}
          onChange={(e) => filter(e.target.value)}
        >
          <option value="">All roles</option>
          {staffRoles.map((r) => (
            <option key={r} value={r}>
              {roles[r]}
            </option>
          ))}
        </select>
        <select
          aria-label="Filter by status"
          value={active}
          onChange={(e) => status(e.target.value)}
        >
          <option value="">All statuses</option>
          <option value="true">Active</option>
          <option value="false">Inactive</option>
        </select>
        <button className="gold" onClick={() => setEdit(null)}>
          <Plus size={17} />
          New employee
        </button>
      </Filter>
      <ReportActions report={{
        title: 'Staff',
        columns: ['Employee', 'Role', 'Status'],
        rows: rows.map((e) => [e.fullName, roles[e.role], e.isActive ? 'Active' : 'Inactive']),
      }} />
      <Grid
        head={['Employee', 'Username', 'Role', 'Status', 'Manage']}
        count={rows.length}
      >
        {rows.map((e) => (
          <tr key={e.employeeId} onClick={() => setEdit(e)}>
            <td>
              <div className="person">
                <Avatar name={e.fullName} />
                <div>
                  {e.fullName}
                  {e.userId === user.userId ? ' (you)' : ''}
                  <small>{e.email}</small>
                </div>
              </div>
            </td>
            <td>{e.username}</td>
            <td>{roles[e.role]}</td>
            <td>
              <Active value={e.isActive} />
            </td>
            <td>
              <More label="Edit" onClick={() => setEdit(e)} />
            </td>
          </tr>
        ))}
      </Grid>
      {edit !== undefined && (
        <StaffEditor
          employee={edit || undefined}
          close={() => setEdit(undefined)}
        />
      )}
    </section>
  )
}
