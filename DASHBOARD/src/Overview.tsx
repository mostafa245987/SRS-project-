import ReportActions from './ReportActions'
import { useState } from 'react'
import {
  AreaChart,
  Area,
  BarChart,
  Bar,
  ResponsiveContainer,
  Tooltip,
  CartesianGrid,
  XAxis,
  YAxis,
} from 'recharts'
import {
  CalendarDays,
  CheckCheck,
  ClipboardList,
  Wrench,
  Users,
  Timer,
  Boxes,
  ChevronLeft,
  ChevronRight,
  ArrowUpRight,
  CarFront,
} from 'lucide-react'
import { day, shop, states, statuses, dateTime, type Status } from './domain'
import { useApp } from './ui'
const colors: Record<Status, string> = {
  PENDING: '#a5b7ce',
  IN_SERVICE: '#eda619',
  WAITING_FOR_PARTS: '#d97646',
  COMPLETED: '#377ba0',
  DELIVERED: '#13345B',
  CANCELLED: '#c8ced6',
}
const navy = '#13345B',
  gold = '#F5A623'
const short = (d: string) =>
  new Date(d + 'T12:00Z').toLocaleDateString('en-GB', {
    month: 'short',
    day: 'numeric',
    timeZone: 'UTC',
  })
function Calendar() {
  const { data, go, user } = useApp()
  const bookings = ['CUSTOMER', 'SERVICE_ADVISOR'].includes(user.role)
  const today = shop().slice(0, 10)
  const [selected, setSelected] = useState(today)
  const month = new Date(selected + 'T12:00Z')
  month.setUTCDate(1)
  const shift = (delta: number) => {
    month.setUTCMonth(month.getUTCMonth() + delta)
    setSelected(day(month))
  }
  const days = new Date(
    Date.UTC(month.getUTCFullYear(), month.getUTCMonth() + 1, 0),
  ).getUTCDate()
  const events = [
    ...data.appointments
      .filter((a) => a.status === 'BOOKED')
      .map((a) => ({
        time: a.requestedDatetime,
        name: a.vehicleName,
        kind: 'Booking',
      })),
    ...data.orders
      .filter(
        (o) =>
          o.estimatedCompletion &&
          !['DELIVERED', 'CANCELLED', 'COMPLETED'].includes(o.status),
      )
      .map((o) => ({
        time: o.estimatedCompletion!,
        name: o.orderNumber,
        kind: 'Pickup ETA',
      })),
  ].sort((a, b) => a.time.localeCompare(b.time))
  const selectedEvents = events.filter((e) => day(e.time) === selected)
  return (
    <section className="panel calendar">
      <div className="spread">
        <h2>
          {month.toLocaleDateString('en-GB', {
            month: 'long',
            year: 'numeric',
            timeZone: 'UTC',
          })}
        </h2>
        <div className="inline">
          <button
            className="icon"
            aria-label="Previous month"
            onClick={() => shift(-1)}
          >
            <ChevronLeft />
          </button>
          <button
            className="icon"
            aria-label="Next month"
            onClick={() => shift(1)}
          >
            <ChevronRight />
          </button>
        </div>
      </div>
      <div className="week">
        {['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'].map((w) => (
          <small key={w}>{w}</small>
        ))}
        {Array.from({ length: month.getUTCDay() }, (_, i) => (
          <span key={'pad' + i} />
        ))}
        {Array.from({ length: days }, (_, i) => {
          const value = selected.slice(0, 8) + String(i + 1).padStart(2, '0'),
            has = events.some((e) => day(e.time) === value)
          return (
            <button
              aria-label={value}
              key={value}
              aria-pressed={selected === value}
              className={
                (has ? 'event ' : '') + (today === value ? 'today' : '')
              }
              onClick={() => setSelected(value)}
            >
              {i + 1}
            </button>
          )
        })}
      </div>
      <div className="events">
        <strong>
          {short(selected)} ·{' '}
          {bookings ? 'Bookings & pickups' : 'Pickup estimates'}
        </strong>
        {selectedEvents.length === 0 ? (
          <small>No scheduled activity</small>
        ) : (
          selectedEvents.map((e, i) => (
            <div key={i}>
              <b>{dateTime(e.time).slice(-5)}</b> {e.kind} · {e.name}
            </div>
          ))
        )}
      </div>
      {bookings && (
        <button className="link" onClick={() => go('/appointments')}>
          View appointments <ChevronRight size={16} />
        </button>
      )}
    </section>
  )
}
function Completion() {
  const { data, go, user } = useApp()
  const [all, setAll] = useState(false)
  const counts = data.counts,
    total = Object.values(counts).reduce((a, b) => a + b, 0),
    done = counts.COMPLETED + counts.DELIVERED
  const percent = total ? Math.round((100 * done) / total) : 0
  return (
    <section className="panel completion">
      <h2>Order completion</h2>
      <div className="ringRow">
        <div
          className="ring"
          style={{
            background:
              'conic-gradient(' + gold + ' ' + percent + '%, ' + navy + ' 0)',
          }}
        >
          <div>
            <b>{total ? percent + '%' : '—'}</b>
            <small>Complete</small>
          </div>
        </div>
        <div className="legend">
          {statuses.map((k) => (
            <div key={k}>
              <i style={{ background: colors[k] }} />
              {states[k]}
              <strong>{counts[k]}</strong>
            </div>
          ))}
        </div>
      </div>
      <div className="spread">
        <small>
          {done} of {total} finished
        </small>
        <button
          className="gold"
          onClick={() => (user.role === 'ADMIN' ? setAll(!all) : go('/orders'))}
        >
          {user.role === 'ADMIN'
            ? all
              ? 'Hide overdue'
              : 'View overdue'
            : 'View orders'}
          <ArrowUpRight size={16} />
        </button>
      </div>
      {all && (
        <div className="events">
          {data.orders.length
            ? data.orders.map((o) => (
                <div key={o.serviceOrderId}>
                  {o.orderNumber} · {o.plateNumber} ·{' '}
                  {dateTime(o.estimatedCompletion)}
                </div>
              ))
            : 'No overdue orders'}
        </div>
      )}
    </section>
  )
}
export default function Overview() {
  const { data, user, go } = useApp()
  const [period, setPeriod] = useState(7)
  const admin = user.role === 'ADMIN',
    tech = user.role === 'TECHNICIAN',
    owner = user.role === 'CUSTOMER'
  const total = Object.values(data.counts).reduce((a, b) => a + b, 0),
    active = data.counts.IN_SERVICE,
    finished = data.counts.COMPLETED + data.counts.DELIVERED
  const booked = data.appointments.filter((a) => a.status === 'BOOKED').length
  const kpis: ReadonlyArray<readonly [string, number, typeof Users]> = admin
    ? ([
        ['Total orders', total, ClipboardList],
        ['Overdue', data.orders.length, Timer],
        ['Low stock', data.lowStock, Boxes],
        ['Active staff', data.staff.filter((e) => e.isActive).length, Users],
      ] as const)
    : ([
        [
          tech ? 'Assigned orders' : owner ? 'My orders' : 'Service orders',
          total,
          ClipboardList,
        ],
        ['In service', active, Wrench],
        tech
          ? ['Waiting for parts', data.counts.WAITING_FOR_PARTS, Timer]
          : ['Appointments', booked, CalendarDays],
        ['Finished', finished, CheckCheck],
      ] as const)
  const dates = admin || tech
  const datasets = dates
    ? [
        data.orders
          .filter((o) => o.status === 'IN_SERVICE')
          .map((o) => day(o.estimatedCompletion)),
        data.orders
          .filter(
            (o) => o.status === 'PENDING' || o.status === 'WAITING_FOR_PARTS',
          )
          .map((o) => day(o.estimatedCompletion)),
      ]
    : [
        data.orders.map((o) => day(o.receivedAt)),
        data.appointments.map((a) => day(a.requestedDatetime)),
      ]
  const labels = dates
    ? ['In service', 'Pending or waiting']
    : ['Orders received', 'Appointments']
  const rows = Array.from({ length: period }, (_, i) => {
    const d = day(new Date(Date.now() + (i - period + 1) * 86400000))
    return {
      name: short(d),
      a: datasets[0].filter((x) => x === d).length,
      b: datasets[1].filter((x) => x === d).length,
    }
  })
  const graph = (area: boolean) => {
    const props = {
      data: rows,
      margin: { top: 8, right: 6, left: -21, bottom: 0 },
    }
    const common = (
      <>
        <CartesianGrid
          vertical={false}
          stroke="#e6ecf3"
          strokeDasharray="4 4"
        />
        <XAxis
          dataKey="name"
          tickLine={false}
          axisLine={false}
          tickMargin={10}
          minTickGap={8}
          fontSize={11}
        />
        <YAxis
          allowDecimals={false}
          axisLine={false}
          tickLine={false}
          width={48}
          fontSize={11}
        />
        <Tooltip
          cursor={{ fill: '#8397b015', stroke: '#b6c7db' }}
          isAnimationActive={false}
        />
      </>
    )
    return (
      <div className="graph">
        {!rows.some((r) => r.a + r.b) ? (
          <div className="blank">No dated activity in this period</div>
        ) : (
          <ResponsiveContainer width="100%" height="100%">
            {area ? (
              <AreaChart {...props}>
                <defs>
                  {[navy, gold].map((v, i) => (
                    <linearGradient
                      key={i}
                      id={'tone' + i}
                      x1="0"
                      x2="0"
                      y1="0"
                      y2="1"
                    >
                      <stop offset="0%" stopColor={v} stopOpacity={0.45} />
                      <stop offset="100%" stopColor={v} stopOpacity={0.015} />
                    </linearGradient>
                  ))}
                </defs>
                {common}
                {[navy, gold].map((v, i) => (
                  <Area
                    key={v}
                    dataKey={i ? 'b' : 'a'}
                    name={labels[i]}
                    type="monotone"
                    strokeWidth={3}
                    stroke={v}
                    fill={'url(#tone' + i + ')'}
                    isAnimationActive={false}
                  />
                ))}
              </AreaChart>
            ) : (
              <BarChart {...props} barGap={3} barCategoryGap="20%">
                {common}
                {[navy, gold].map((v, i) => (
                  <Bar
                    key={v}
                    dataKey={i ? 'b' : 'a'}
                    name={labels[i]}
                    fill={v}
                    radius={[4, 4, 0, 0]}
                    maxBarSize={28}
                    isAnimationActive={false}
                  />
                ))}
              </BarChart>
            )}
          </ResponsiveContainer>
        )}
      </div>
    )
  }
  const key = (
    <div className="chartKey">
      {labels.map((v, i) => (
        <span key={v}>
          <i style={{ background: i ? gold : navy }} />
          {v}
        </span>
      ))}
    </div>
  )
  return (
    <>
      <ReportActions report={{
        title: 'Dashboard overview',
        columns: ['Section', 'Metric', 'Value'],
        rows: [
          ...kpis.map(([label, value]) => ['Summary', label, value]),
          ...statuses.map((status) => ['Order status', states[status], data.counts[status]]),
          ...rows.flatMap((row) => [[row.name, labels[0], row.a], [row.name, labels[1], row.b]]),
        ],
      }} />
      <div className="kpis">
        {kpis.map(([label, val, Icon]) => (
          <div className="panel kpi" key={label}>
            <div>
              <span>{label}</span>
              <strong>{val}</strong>
            </div>
            <span className="tile">
              <Icon />
            </span>
          </div>
        ))}
      </div>
      <div className="overview">
        <section className="panel chart">
          <div className="spread">
            <h2>
              {admin
                ? 'Overdue pickups'
                : tech
                  ? 'Pickup workload'
                  : 'Workshop activity'}
            </h2>
            <button
              className="gold"
              onClick={() =>
                go(admin ? '/admin/users' : tech ? '/orders' : '/appointments')
              }
            >
              {admin ? 'Manage staff' : tech ? 'Assigned work' : 'Appointments'}
              <ArrowUpRight size={16} />
            </button>
          </div>
          {key}
          {graph(false)}
        </section>
        <Completion />
        <section className="panel chart trend">
          <div className="spread">
            <h2>{dates ? 'Pickup trend' : 'Activity trend'}</h2>
            <select
              value={period}
              aria-label="Chart period"
              onChange={(e) => setPeriod(+e.target.value)}
            >
              {[7, 14, 30].map((n) => (
                <option key={n} value={n}>
                  Last {n} days
                </option>
              ))}
            </select>
          </div>
          {key}
          {graph(true)}
          <div className="footnote">
            <CarFront size={17} />
            {dates
              ? 'Based on recorded pickup estimates'
              : 'Based on check-in and appointment dates'}{' '}
            · UTC+02:00
          </div>
        </section>
        <Calendar />
      </div>
    </>
  )
}
