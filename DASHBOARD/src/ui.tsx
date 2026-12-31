import {
  createContext,
  useContext,
  useEffect,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
  type FormEvent,
} from 'react'
import { X, ChevronRight, Search, CarFront } from 'lucide-react'
import {
  states,
  err,
  type User,
  type Api,
  type Data,
  type Status,
  type Path,
} from './domain'
export type Session = {
  user: User
  demo: boolean
  api: Api
  generation: number
  valid: () => boolean
  signal: AbortSignal
}
type Workspace = Session & {
  data: Data
  revision: number
  sync: () => void
  go: (page: Path) => void
  notify: (s: string) => void
  toast: string
  busy: boolean
  write: (
    path: string,
    method: string,
    body: unknown,
    message: string,
  ) => Promise<any>
}
export const Context = createContext<Workspace>(null!)
export const useApp = () => useContext(Context)
export function useResource<T>(
  s: Session,
  key: string,
  rev: number,
  read: (signal: AbortSignal) => Promise<T>,
) {
  const [state, set] = useState<{
    key: string
    value?: T
    error?: string
    time?: Date
    loading: boolean
  }>({ key, loading: true })
  useEffect(() => {
    const controller = new AbortController()
    if (!key) return
    set((prev) => ({ ...(prev.key === key ? prev : {}), key, loading: true }))
    const signal = AbortSignal.any([controller.signal, s.signal])
    read(signal)
      .then((value) => {
        if (!signal.aborted && s.valid())
          set({ key, value, time: new Date(), loading: false })
      })
      .catch((e) => {
        if (!signal.aborted && s.valid())
          set((prev) => ({ ...prev, key, loading: false, error: err(e) }))
      })
    return () => controller.abort()
  }, [s.generation, key, rev])
  return key === state.key ? state : { key, loading: true }
}
export function Brand() {
  return (
    <div className="brand">
      <span />
      AutoCare
    </div>
  )
}
export function Avatar({ name }: { name: string }) {
  return (
    <span className="avatar">
      {name
        .trim()
        .split(/\s+/)
        .slice(0, 2)
        .map((s) => s[0])
        .join('')}
    </span>
  )
}
export function Badge({ status }: { status: Status }) {
  return <span className={'badge ' + status}>{states[status]}</span>
}
export function Drawer({
  title,
  close,
  children,
}: {
  title: string
  close: () => void
  children: ReactNode
}) {
  const ref = useRef<HTMLDialogElement>(null),
    { toast } = useApp()
  useEffect(() => {
    const d = ref.current!
    d.showModal()
    return () => d.close()
  }, [])
  return (
    <dialog
      ref={ref}
      aria-label={title}
      onCancel={(e) => {
        e.preventDefault()
        close()
      }}
      onClick={(e) => {
        if (
          e.target === ref.current &&
          e.clientX < ref.current.getBoundingClientRect().left
        )
          close()
      }}
    >
      <header>
        <h2>{title}</h2>
        <button className="icon" aria-label="Close" onClick={close}>
          <X />
        </button>
      </header>
      <div className="drawer">{children}</div>
      {toast && (
        <div className="toast" role="status">
          {toast}
        </div>
      )}
    </dialog>
  )
}
export function Load({
  error,
  loading,
}: {
  error?: string
  loading?: boolean
}) {
  const { sync } = useApp()
  return error ? (
    <div role="alert" className="error">
      {error} <button onClick={sync}>Retry</button>
    </div>
  ) : loading ? (
    <p role="status">Loading…</p>
  ) : null
}
export function Form({
  submit,
  children,
}: {
  submit: (values: FormData) => Promise<unknown>
  children: ReactNode
}) {
  const { busy } = useApp()
  const [error, setError] = useState('')
  async function send(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (busy) return
    const f = e.currentTarget
    setError('')
    try {
      await submit(new FormData(f))
    } catch (e) {
      setError(err(e))
    }
  }
  return (
    <form onSubmit={send}>
      <fieldset disabled={busy}>{children}</fieldset>
      {error && (
        <p role="alert" className="error">
          {error}
        </p>
      )}
    </form>
  )
}
export function Filter({
  value,
  onChange,
  placeholder,
  children,
}: {
  value: string
  onChange: (s: string) => void
  placeholder: string
  children?: ReactNode
}) {
  return (
    <div className="filter">
      <label className="search">
        <Search size={17} />
        <input
          type="search"
          placeholder={placeholder}
          aria-label={placeholder}
          value={value}
          onChange={(e) => onChange(e.target.value)}
        />
      </label>
      {children}
    </div>
  )
}
export function Grid({
  head,
  children,
  count,
  empty = 'No matches. Try another filter.',
}: {
  head: string[]
  count: number
  children: ReactNode
  empty?: string
}) {
  return (
    <div className="table-wrap">
      <table
        style={
          Object.fromEntries(
            head.map((h, i) => ['--column' + (i + 1), JSON.stringify(h)]),
          ) as CSSProperties
        }
      >
        <thead>
          <tr>
            {head.map((h) => (
              <th key={h}>{h}</th>
            ))}
          </tr>
        </thead>
        <tbody>{children}</tbody>
      </table>
      {!count && (
        <div className="blank">
          <CarFront />
          {empty}
        </div>
      )}
    </div>
  )
}
export function More({
  label,
  onClick,
}: {
  label: string
  onClick: () => void
}) {
  return (
    <button className="link" onClick={onClick}>
      {label}
      <ChevronRight size={16} />
    </button>
  )
}
export const get = (f: FormData, name: string) =>
  String(f.get(name) ?? '').trim()
