import { useState } from 'react'
import ReportActions from './ReportActions'
import { CarFront, Trash2, ScanLine } from 'lucide-react'
import {
  type Order,
  type Detail,
  type Line,
  type Quote,
  type WorkItem,
  type Status,
  states,
  statuses,
  label,
  iso,
  shop,
  dateTime,
  err,
} from './domain'
import {
  Grid,
  Drawer,
  Load,
  useResource,
  useApp,
  Badge,
  Form,
  Filter,
  get,
} from './ui'
import { loadDetail, Failure } from './api'

export default function Orders() {
  const { data, user } = useApp()
  const [query, search] = useState(''),
    [filter, change] = useState(''),
    [id, choose] = useState<number>()
  const advisor = user.role === 'SERVICE_ADVISOR'
  const rows = data.orders.filter(
    (o) =>
      (!filter || filter === o.status) &&
      [
        o.orderNumber,
        o.plateNumber,
        o.vehicleName,
        o.customerName,
        o.assignedTechnician?.fullName,
      ]
        .join(' ')
        .toLowerCase()
        .includes(query.trim().toLowerCase()),
  )
  const columns = ['Order', 'Vehicle', ...(advisor ? ['Customer', 'Technician'] : []), 'Status', user.role === 'CUSTOMER' ? 'Received' : 'Pickup ETA']
  const report = {
    title: 'Service orders',
    columns,
    rows: rows.map((o) => [o.orderNumber, [o.vehicleName, o.plateNumber].filter(Boolean).join(' / '), ...(advisor ? [o.customerName, o.assignedTechnician?.fullName || 'Unassigned'] : []), states[o.status], dateTime(user.role === 'CUSTOMER' ? o.receivedAt : o.estimatedCompletion)]),
  }
  const selected = data.orders.find((o) => o.serviceOrderId === id)
  return (
    <section className="panel listing">
      <Filter
        value={query}
        onChange={search}
        placeholder={
          advisor
            ? 'Order, vehicle, customer or technician'
            : 'Find an order or vehicle'
        }
      >
        <select
          aria-label="Order status"
          value={filter}
          onChange={(e) => change(e.target.value)}
        >
          <option value="">All statuses</option>
          {statuses.map((s) => (
            <option key={s} value={s}>
              {states[s]}
            </option>
          ))}
        </select>
      </Filter>
      <ReportActions report={report} />
      <Grid head={columns} count={rows.length}>
        {rows.map((o) => (
          <tr key={o.serviceOrderId} onClick={() => choose(o.serviceOrderId)}>
            <td>
              <button className="link">{o.orderNumber}</button>
            </td>
            <td>
              <div>
                {o.vehicleName}
                <small>{o.plateNumber}</small>
              </div>
            </td>
            {advisor && (
              <>
                <td>{o.customerName}</td>
                <td>{o.assignedTechnician?.fullName || 'Unassigned'}</td>
              </>
            )}
            <td>
              <Badge status={o.status} />
            </td>
            <td>
              {dateTime(
                user.role === 'CUSTOMER' ? o.receivedAt : o.estimatedCompletion,
              )}
            </td>
          </tr>
        ))}
      </Grid>
      {selected && (
        <Drawer title={selected.orderNumber} close={() => choose(undefined)}>
          <OrderView row={selected} key={id} />
        </Drawer>
      )}
    </section>
  )
}
function OrderView({ row }: { row: Order }) {
  const s = useApp(),
    role = s.user.role
  const r = useResource(s, String(row.serviceOrderId), s.revision, (signal) =>
    loadDetail(s.api, role, row, signal),
  )
  const d = r.value
  if (!d || r.error) return <Load error={r.error} loading={r.loading} />
  const { order: o, estimate: q, invoice } = d
  const p = '/service-orders/' + o.serviceOrderId,
    st = o.status
  const steps: Status[] =
    st === 'CANCELLED'
      ? ['PENDING', 'CANCELLED']
      : [
          'PENDING',
          'IN_SERVICE',
          ...(st === 'WAITING_FOR_PARTS' ? ['WAITING_FOR_PARTS' as const] : []),
          'COMPLETED',
          'DELIVERED',
        ]
  return (
    <>
      <div className="spread">
        <Badge status={st} />
        {o.receivedAt && <small>Received {dateTime(o.receivedAt)}</small>}
      </div>
      <h3 className="inline">
        <CarFront />
        {o.vehicleName} · {o.plateNumber}
      </h3>
      <p>
        {role === 'CUSTOMER' ? s.user.fullName : o.customerName}{' '}
        {role === 'SERVICE_ADVISOR' &&
          o.assignedTechnician &&
          ' · ' + o.assignedTechnician.fullName}
      </p>
      {o.reportedProblem && <p>{o.reportedProblem}</p>}
      <ol className="timeline" aria-label="Order progress">
        {steps.map((k, i) => (
          <li
            className={i <= steps.indexOf(st) ? 'reached' : ''}
            key={k}
            aria-current={st === k ? 'step' : undefined}
          >
            {states[k]}
          </li>
        ))}
      </ol>
      <p>{o.statusSummary}</p>
      {st === 'CANCELLED' ? (
        <p>{o.cancellationReason}</p>
      ) : (
        <p>Pickup estimate · {dateTime(o.estimatedCompletion)} UTC+02</p>
      )}
      {q && (
        <>
          <h3>Estimate · Version {q.versionNumber}</h3>
          {q.items.map((l, i) => (
            <div key={i} className="line">
              <span>
                {l.description}
                <small>
                  {l.quantity} × {l.unitPrice}
                </small>
              </span>
              <b>{l.lineTotal ?? (+l.quantity * +l.unitPrice).toFixed(2)}</b>
            </div>
          ))}
          <div className="line">
            <b>Total</b>
            <b>
              {q.currency} {q.total}
            </b>
          </div>
          <p>{q.customerNotes}</p>
          {q.currentDecision ? (
            <p>Decision · {label(q.currentDecision.decision)}</p>
          ) : (
            role === 'CUSTOMER' &&
            st === 'PENDING' && (
              <Form
                submit={async (f) => {
                  await s.write(
                    p + '/estimate/decision',
                    'POST',
                    {
                      versionNumber: q.versionNumber,
                      versionHash: q.versionHash,
                      decision: get(f, 'decision'),
                    },
                    'Decision submitted',
                  )
                }}
              >
                <label>
                  Estimate decision
                  <select name="decision" required defaultValue="">
                    <option value="" disabled>
                      Choose a decision
                    </option>
                    <option value="APPROVED">Approve</option>
                    <option value="DECLINED">Decline</option>
                  </select>
                </label>
                <button className="gold">Confirm decision</button>
              </Form>
            )
          )}
        </>
      )}
      {!q && role !== 'TECHNICIAN' && <p>No estimate published.</p>}
      {invoice && (
        <div className="notice">
          {invoice.invoiceNumber} · {invoice.currency} {invoice.totalAmount} ·{' '}
          {invoice.paymentStatus}
        </div>
      )}
      {st === 'WAITING_FOR_PARTS' && role !== 'CUSTOMER' && (
        <Form
          submit={() => s.write(p + '/resume', 'POST', {}, 'Service resumed')}
        >
          <button className="gold">Resume service</button>
        </Form>
      )}
      {role === 'SERVICE_ADVISOR' && <Advisor key={st} d={d} p={p} />}
      {role === 'TECHNICIAN' && <Technician key={st} d={d} p={p} />}
    </>
  )
}
function Advisor({ d, p }: { d: Detail; p: string }) {
  const { data, write } = useApp(),
    [cancel, set] = useState(false)
  const { order: o, estimate: q } = d,
    st = o.status
  if (['CANCELLED', 'DELIVERED'].includes(st)) return null
  return (
    <>
      {st === 'PENDING' && (
        <>
          <details open={!o.assignedTechnician}>
            <summary>Technician assignment</summary>
            <Form
              submit={(f) =>
                write(
                  p + '/assignment',
                  'PUT',
                  { technicianId: +get(f, 'tech') },
                  'Technician assigned',
                )
              }
            >
              <label>
                Technician
                <select
                  key={o.assignedTechnician?.employeeId}
                  name="tech"
                  required
                  defaultValue={o.assignedTechnician?.employeeId || ''}
                >
                  <option value="" disabled>
                    Select a technician
                  </option>
                  {data.technicians.map((t) => (
                    <option key={t.employeeId} value={t.employeeId}>
                      {t.fullName}
                    </option>
                  ))}
                </select>
              </label>
              <button className="gold">Assign technician</button>
            </Form>
          </details>
          {q?.editable === false ? (
            <p>{q.editBlockedReason || 'Estimate locked'}</p>
          ) : (
            <Estimate key={q?.versionNumber} q={q} p={p} />
          )}
        </>
      )}
      {st === 'COMPLETED' &&
        (d.invoice?.paymentStatus === 'PAID' &&
        Number(d.invoice.remainingBalance) === 0 ? (
          <details>
            <summary>Record vehicle handover</summary>
            <Form
              submit={(f) =>
                write(
                  p + '/deliver',
                  'POST',
                  { receiverName: get(f, 'receiverName') },
                  'Vehicle delivered',
                )
              }
            >
              <label>
                Receiver name
                <input name="receiverName" required maxLength={100} />
              </label>
              <label className="choice">
                <input type="checkbox" required />I confirm the vehicle has been
                handed over
              </label>
              <button className="gold">Confirm handover</button>
            </Form>
          </details>
        ) : (
          <p>Handover requires a settled invoice.</p>
        ))}
      <details>
        <summary>Update pickup estimate</summary>
        <Form
          submit={(f) =>
            write(
              p + '/estimated-completion',
              'PATCH',
              {
                estimatedCompletion: get(f, 'eta') ? iso(get(f, 'eta')) : null,
              },
              'Pickup estimate saved',
            )
          }
        >
          <label>
            Workshop time (UTC+02:00)
            <input
              key={o.estimatedCompletion}
              type="datetime-local"
              name="eta"
              defaultValue={
                o.estimatedCompletion
                  ? shop(new Date(o.estimatedCompletion))
                  : ''
              }
            />
          </label>
          <small>Leave blank to clear the estimate.</small>
          <button>Save pickup time</button>
        </Form>
      </details>
      {st !== 'COMPLETED' &&
        (cancel ? (
          <Form
            submit={(f) =>
              write(
                p + '/cancel',
                'POST',
                {
                  reason: get(f, 'reason'),
                  customerApprovedCancellation: st === 'IN_SERVICE',
                  customerRefusedDelay: st === 'WAITING_FOR_PARTS',
                },
                'Order cancelled',
              )
            }
          >
            <label>
              Cancellation reason
              <textarea name="reason" required maxLength={1000} />
            </label>
            {st !== 'PENDING' && (
              <label className="choice">
                <input type="checkbox" required />
                {st === 'IN_SERVICE'
                  ? 'Customer approved cancellation'
                  : 'Customer refused the parts delay'}
              </label>
            )}
            <div className="inline">
              <button type="button" onClick={() => set(false)}>
                Keep order
              </button>
              <button className="danger">Confirm cancellation</button>
            </div>
          </Form>
        ) : (
          <button className="danger" onClick={() => set(true)}>
            Cancel order
          </button>
        ))}
    </>
  )
}
function Estimate({ p, q }: { p: string; q?: Quote }) {
  const { write, data } = useApp()
  const [lines, set] = useState<Line[]>(q?.items || [])
  function update(i: number, changes: Partial<Line>) {
    set(lines.map((l, j) => (i === j ? { ...l, ...changes } : l)))
  }
  return (
    <details>
      <summary>{q ? 'Revise' : 'Create'} estimate</summary>
      <Form
        submit={(f) =>
          write(
            p + '/estimate',
            'PUT',
            {
              expectedVersionNumber: q?.versionNumber ?? 0,
              expectedVersionHash: q?.versionHash ?? null,
              customerNotes: get(f, 'message'),
              items: lines.map(
                ({
                  lineType,
                  serviceTypeId,
                  serviceOrderItemId,
                  description,
                  quantity,
                  unitPrice,
                }) => ({
                  lineType,
                  serviceTypeId,
                  serviceOrderItemId,
                  description,
                  quantity,
                  unitPrice,
                }),
              ),
            },
            'Estimate published',
          )
        }
      >
        {lines.map((l, i) => (
          <div className="entry" key={i}>
            {l.lineType === 'SERVICE' ? (
              <label>
                Service
                <select
                  required
                  value={l.serviceTypeId || ''}
                  onChange={(e) => {
                    const a = data.services.find(
                      (a) => a.serviceTypeId === +e.target.value,
                    )!
                    update(i, {
                      serviceTypeId: a.serviceTypeId,
                      serviceOrderItemId: undefined,
                      description: a.name,
                      unitPrice: a.standardPrice,
                    })
                  }}
                >
                  <option disabled value="">
                    Select service
                  </option>
                  {data.services.map((a) => (
                    <option value={a.serviceTypeId} key={a.serviceTypeId}>
                      {a.name}
                    </option>
                  ))}
                </select>
              </label>
            ) : (
              <label>
                Part
                <input
                  required
                  maxLength={200}
                  value={l.description}
                  onChange={(e) => update(i, { description: e.target.value })}
                />
              </label>
            )}
            <div className="inline">
              <label>
                Quantity
                <input
                  required
                  type="number"
                  min=".01"
                  step=".01"
                  value={l.quantity}
                  onChange={(e) => update(i, { quantity: e.target.value })}
                />
              </label>
              <label>
                Unit price {q?.currency}
                <input
                  required
                  type="number"
                  min="0"
                  step=".01"
                  value={l.unitPrice}
                  onChange={(e) => update(i, { unitPrice: e.target.value })}
                />
              </label>
              <button
                type="button"
                aria-label="Remove line"
                onClick={() => set(lines.filter((_, j) => i !== j))}
              >
                <Trash2 size={16} />
              </button>
            </div>
          </div>
        ))}
        <div className="inline">
          {(['SERVICE', 'PART'] as const).map((lineType) => (
            <button
              type="button"
              key={lineType}
              onClick={() =>
                set([
                  ...lines,
                  { lineType, description: '', quantity: '1', unitPrice: '' },
                ])
              }
            >
              Add {lineType.toLowerCase()}
            </button>
          ))}
        </div>
        <label>
          Message to customer
          <textarea
            name="message"
            maxLength={500}
            defaultValue={q?.customerNotes}
          />
        </label>
        <button className="gold" disabled={!lines.length}>
          Publish estimate
        </button>
      </Form>
    </details>
  )
}
function Technician({ d, p }: { d: Detail; p: string }) {
  const s = useApp(),
    [notes, set] = useState(''),
    [activity, change] = useState('')
  const o = d.order,
    path = '/technician/orders/' + o.serviceOrderId
  return (
    <>
      {o.status === 'PENDING' &&
        (o.allowedNextStatuses?.includes('IN_SERVICE') ? (
          <Form
            submit={() =>
              s.write(
                p + '/status',
                'PATCH',
                { newStatus: 'IN_SERVICE' },
                'Work started',
              )
            }
          >
            <button className="gold">Start service</button>
          </Form>
        ) : (
          <p>Waiting for estimate approval.</p>
        ))}
      <h3>Service checklist</h3>
      {d.items?.map((item) =>
        d.canEditWork && item.workStatus !== 'CANCELLED' ? (
          <Checklist
            key={item.itemId + '-' + item.workStatus}
            item={item}
            path={path}
          />
        ) : (
          <p key={item.itemId}>
            {item.serviceName} · {label(item.workStatus)}
          </p>
        ),
      )}
      {d.canEditWork && (
        <>
          <Sensors
            path={path}
            append={(text) => set((v) => [v, text].filter(Boolean).join('\n'))}
          />
          <h3>Add work log</h3>
          <Form
            submit={async (f) => {
              await s.write(
                path + '/work-logs',
                'POST',
                {
                  activityDescription: get(f, 'activity'),
                  diagnosticResult: notes.trim(),
                },
                'Work log saved',
              )
              set('')
              change('')
            }}
          >
            <label>
              Activity
              <textarea
                required
                name="activity"
                value={activity}
                onChange={(e) => change(e.target.value)}
                maxLength={2000}
              />
            </label>
            <label>
              Diagnostic notes
              <textarea
                maxLength={2000}
                value={notes}
                onChange={(e) => set(e.target.value)}
              />
            </label>
            {notes.length > 2000 && (
              <small>Shorten the draft to 2,000 characters to save.</small>
            )}
            <button className="gold" disabled={notes.length > 2000}>
              Save work log
            </button>
          </Form>
        </>
      )}
      <h3>Work history</h3>
      {d.workLogs?.length ? (
        d.workLogs.map((l, i) => (
          <div className="entry" key={i}>
            {l.activityDescription}
            <p>{l.diagnosticResult}</p>
          </div>
        ))
      ) : (
        <p>No work logged yet.</p>
      )}
      {d.canEditWork && (
        <Form
          submit={() =>
            s.write(p + '/complete', 'POST', {}, 'Service completed')
          }
        >
          <button>Complete service</button>
        </Form>
      )}
    </>
  )
}
function Checklist({ item, path }: { item: WorkItem; path: string }) {
  const { write } = useApp()
  const next: Record<string, string> = {
    PLANNED: 'IN_PROGRESS',
    IN_PROGRESS: 'DONE',
  }
  return (
    <details>
      <summary>
        {item.serviceName} · {label(item.workStatus)}
      </summary>
      <Form
        submit={(f) =>
          write(
            path + '/items/' + item.itemId,
            'PATCH',
            {
              workStatus: get(f, 'status'),
              workNotes: get(f, 'notes'),
              laborMinutes: get(f, 'minutes') ? +get(f, 'minutes') : null,
            },
            'Checklist saved',
          )
        }
      >
        <label>
          Work status
          <select name="status">
            {[item.workStatus, next[item.workStatus]]
              .filter(Boolean)
              .map((v) => (
                <option key={v} value={v}>
                  {label(v)}
                </option>
              ))}
          </select>
        </label>
        <label>
          Labor minutes
          <input
            name="minutes"
            type="number"
            min="0"
            defaultValue={item.laborMinutes}
          />
        </label>
        <label>
          Work notes
          <textarea
            maxLength={2000}
            name="notes"
            defaultValue={item.workNotes}
          />
        </label>
        <button>Save checklist</button>
      </Form>
    </details>
  )
}
function Sensors({
  path,
  append,
}: {
  path: string
  append: (text: string) => void
}) {
  const { api, signal } = useApp(),
    [kind, choose] = useState('engine'),
    [result, show] = useState(''),
    [busy, set] = useState(false),
    [error, warn] = useState('')
  const heading = 'Sensor-based finding (AI-assisted)'
  async function scan() {
    set(true)
    show('')
    warn('')
    try {
      let url = path + '/' + kind + '-diagnostics/demo'
      const form = await api(url, 'GET', undefined, signal).catch((e) => {
        if (!(e instanceof Failure && e.status === 404)) throw e
        url = '/technician/diagnostics-demo/' + kind
        return api(url, 'GET', undefined, signal)
      })
      const sample = form.fixtures?.[0]
      if (!form.fictionalOnly || !sample?.readings)
        throw Error('No fictional sample available.')
      const r = await api(url, 'POST', { readings: sample.readings }, signal)
      const finding =
        kind === 'engine'
          ? [
              'Normal operation',
              'Rich mixture / fuel delivery',
              'Lean mixture / air–fuel',
              'Low-voltage ignition / combustion',
            ][r.classId]
          : r.codes
              ?.filter((_: string, i: number) => r.scores[i] > 0.5)
              .join(', ') || 'No code above the sample threshold'
      if (!r.fictionalOnly || !finding) throw Error('No result available.')
      show('Fictional sample ' + sample.id + ' · ' + finding)
    } catch (e) {
      warn(
        e instanceof Failure && [404, 403].includes(e.status)
          ? 'Sensor preview unavailable for this order or server.'
          : err(e),
      )
    } finally {
      set(false)
    }
  }
  return (
    <details>
      <summary>{heading}</summary>
      <p>
        Fictional readings only. This preview does not diagnose the vehicle.
      </p>
      <div className="inline">
        <select
          aria-label="Sensor type"
          disabled={busy}
          value={kind}
          onChange={(e) => {
            choose(e.target.value)
            show('')
          }}
        >
          <option value="engine">Engine</option>
          <option value="obd">OBD</option>
        </select>
        <button disabled={busy} onClick={scan}>
          <ScanLine size={16} />
          {busy ? 'Checking…' : 'Run sample'}
        </button>
      </div>
      {error && <p role="alert">{error}</p>}
      {result && (
        <>
          <p>{result}</p>
          <button
            onClick={() => {
              append(heading + ' · ' + result)
              show('')
            }}
          >
            Append to diagnostic draft
          </button>
        </>
      )}
    </details>
  )
}
