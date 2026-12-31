import { useState, useEffect, useRef, useCallback, type FormEvent } from 'react'
import {
  LayoutDashboard,
  ClipboardList,
  CalendarDays,
  Users,
  ShieldCheck,
  LogOut,
  RefreshCw,
  Menu,
  ArrowRight,
  Eye,
  EyeOff,
  WifiOff,
  Check,
  PanelLeftClose,
} from 'lucide-react'
import { roles, pages, access, err, type Role, type Path } from './domain'
import { login, live, loadData } from './api'
import { createDemo, identity } from './demo'
import { Brand, Avatar, Context, useResource, type Session } from './ui'
import Overview from './Overview'
import Orders from './Orders'
import { Appointments, Customers, Staff } from './Operations'

const icons = {
  '/': LayoutDashboard,
  '/orders': ClipboardList,
  '/appointments': CalendarDays,
  '/customers': Users,
  '/admin/users': ShieldCheck,
}
function SignIn({
  start,
  demo,
  message,
}: {
  start: (s: Awaited<ReturnType<typeof login>>) => void
  demo: () => void
  message: string
}) {
  const [show, setShow] = useState(false),
    [pending, setPending] = useState(false),
    [error, setError] = useState(message)
  const attempt = useRef<AbortController | null>(null)
  useEffect(() => () => attempt.current?.abort(), [])
  async function send(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (pending) return
    const form = new FormData(e.currentTarget),
      a = new AbortController()
    attempt.current = a
    setPending(true)
    setError('')
    try {
      const auth = await login(
        String(form.get('username')),
        String(form.get('password')),
        a.signal,
      )
      if (!a.signal.aborted) start(auth)
    } catch (e) {
      if (!a.signal.aborted) {
        setError(err(e))
        setPending(false)
      }
    }
  }
  return (
    <main className="login">
      <section className="welcome">
        <Brand />
        <div>
          <p className="eyebrow">Workshop dashboard</p>
          <h1>
            Every service.
            <br />
            One workspace.
          </h1>
          <p>Follow bookings, track repairs and keep your team up to date.</p>
        </div>
        <svg
          viewBox="0 0 600 240"
          aria-hidden="true"
          fill="none"
          stroke="currentColor"
          strokeWidth="2"
        >
          <g strokeWidth="1" opacity=".32">
            {Array.from({ length: 15 }, (_, i) => (
              <path key={i} d={'M300 70L' + (i * 100 - 400) + ' 240'} />
            ))}
            {[140, 151, 169, 195, 233].map((y) => (
              <path key={y} d={'M0 ' + y + 'H600'} />
            ))}
          </g>
          <g fill="#102f50">
            <path d="M40 170L32 154L39 113Q43 101 158 84L246 36Q267 24 371 31Q409 32 488 87L550 99L563 153L543 168L507 171A52 52 0 0 0 404 171H191A52 52 0 0 0 88 171Z" />
            <path
              d="M184 83L253 44Q263 38 299 39L287 79ZM306 79L318 39L372 41Q392 42 460 86Z"
              fill="#244968"
            />
            <path
              d="M285 83l-5 68h108l38-60M196 150l74 1M51 144L72 144M300 97h19M412 98h15M193 120L410 112"
              opacity=".6"
            />
            <path
              d="M42 115L128 104L98 121H40M506 103L553 107L557 123L527 118Z"
              fill="#f4ba49"
            />
            {[140, 456].map((x) => (
              <g key={x}>
                <circle cx={x} cy="165" r="43" />
                <circle cx={x} cy="165" r="27" />
                {Array.from({ length: 8 }, (_, i) => (
                  <path
                    key={i}
                    transform={'rotate(' + 45 * i + ' ' + x + ' 165)'}
                    d={'M' + x + ' 158v-19'}
                  />
                ))}
                <circle cx={x} cy="165" r="7" />
              </g>
            ))}
          </g>
        </svg>
      </section>
      <section className="signin">
        <form onSubmit={send}>
          <Brand />
          <h1>Sign in</h1>
          <p>Use your AutoCare account to continue.</p>
          <label>
            Username
            <input name="username" autoComplete="username" required />
          </label>
          <label>
            Password
            <span className="pass">
              <input
                name="password"
                type={show ? 'text' : 'password'}
                autoComplete="current-password"
                required
              />
              <button
                className="icon"
                type="button"
                aria-label={show ? 'Hide password' : 'Show password'}
                onClick={() => setShow(!show)}
              >
                {show ? <EyeOff /> : <Eye />}
              </button>
            </span>
          </label>
          {error && (
            <div role="alert" className="error">
              {error}
            </div>
          )}
          <button disabled={pending} className="gold">
            {pending ? 'Signing in…' : error ? 'Retry sign in' : 'Sign in'}
            <ArrowRight size={17} />
          </button>
          <div className="divider">or</div>
          <button
            type="button"
            onClick={() => {
              attempt.current?.abort()
              demo()
            }}
          >
            <WifiOff size={17} />
            Preview Offline Demo
          </button>
        </form>
      </section>
    </main>
  )
}
export default function App() {
  const sessionGeneration = useRef(0),
    controller = useRef<AbortController | null>(null)
  const [session, setSession] = useState<Session>(),
    [message, setMessage] = useState('')
  const demoStore = useRef<ReturnType<typeof createDemo> | null>(null)
  function end(reason = '') {
    ++sessionGeneration.current
    controller.current?.abort()
    demoStore.current = null
    history.replaceState({}, '', '/')
    setMessage(reason)
    setSession(undefined)
  }
  function begin(auth: Awaited<ReturnType<typeof login>> | Role) {
    const gen = ++sessionGeneration.current
    controller.current?.abort()
    const c = new AbortController()
    controller.current = c
    const valid = () => gen === sessionGeneration.current && !c.signal.aborted
    const demo = typeof auth === 'string'
    const user = demo ? identity(auth) : auth.user
    const api = demo
      ? (demoStore.current ??= createDemo())(auth)
      : live(auth.token, () => {
          if (valid()) end('Session expired. Please sign in again.')
        })
    if (!access[user.role].includes(location.pathname as Path))
      history.replaceState({}, '', '/')
    setSession({ user, demo, api, generation: gen, valid, signal: c.signal })
  }
  useEffect(() => () => controller.current?.abort(), [])
  return session ? (
    <Dashboard
      key={session.generation}
      s={session}
      logout={() => end()}
      switchRole={begin}
    />
  ) : (
    <SignIn
      start={begin}
      demo={() => begin('SERVICE_ADVISOR')}
      message={message}
    />
  )
}
function Dashboard({
  s,
  logout,
  switchRole,
}: {
  s: Session
  logout: () => void
  switchRole: (r: Role) => void
}) {
  const { user, demo, api } = s,
    role = user.role
  const [path, setPath] = useState(location.pathname as Path),
    [menu, toggle] = useState(false),
    [revision, bump] = useState(0),
    [toast, notify] = useState(''),
    [busy, setBusy] = useState(false)
  const writing = useRef(false)
  const sync = useCallback(() => {
    if (s.valid() && !writing.current) bump((x) => x + 1)
  }, [s])
  const state = useResource(s, role + path, revision, (signal) =>
    loadData(api, role, path, signal),
  )
  const data = state.value
  const go = (p: Path) => {
    if (!access[role].includes(p)) p = '/'
    if (p !== location.pathname) history.pushState({}, '', p)
    setPath(p)
    toggle(false)
    window.scrollTo(0, 0)
  }
  useEffect(() => {
    const back = () => {
      const p = location.pathname as Path
      if (access[role].includes(p)) setPath(p)
      else {
        history.replaceState({}, '', '/')
        setPath('/')
      }
      toggle(false)
    }
    window.addEventListener('popstate', back)
    return () => window.removeEventListener('popstate', back)
  }, [role])
  useEffect(() => {
    if (demo) return
    const refresh = () => {
      if (document.visibilityState === 'visible') sync()
    }
    const timer = setInterval(refresh, 15000)
    window.addEventListener('focus', refresh)
    document.addEventListener('visibilitychange', refresh)
    return () => {
      clearInterval(timer)
      window.removeEventListener('focus', refresh)
      document.removeEventListener('visibilitychange', refresh)
    }
  }, [demo, sync])
  useEffect(() => {
    if (!toast) return
    const timer = setTimeout(() => notify(''), 4200)
    return () => clearTimeout(timer)
  }, [toast])
  async function write(
    path: string,
    method: string,
    body: unknown,
    message: string,
  ) {
    if (writing.current || !s.valid())
      throw Error('Another request is pending.')
    writing.current = true
    setBusy(true)
    try {
      const result = await api(path, method, body, s.signal)
      if (!s.valid()) throw Error('Session ended.')
      notify(message)
      bump((x) => x + 1)
      return result
    } catch (e) {
      if (s.valid()) bump((x) => x + 1)
      throw e
    } finally {
      writing.current = false
      if (s.valid()) setBusy(false)
    }
  }
  const date = new Date().toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'long',
    year: 'numeric',
    timeZone: 'Etc/GMT-2',
  })
  return (
    <div className={'shell ' + (menu ? 'open' : '')}>
      {menu && (
        <button
          aria-label="Dismiss navigation"
          className="veil"
          onClick={() => toggle(false)}
        />
      )}
      <aside>
        <Brand />
        <button
          className="icon collapse"
          aria-label="Close menu"
          onClick={() => toggle(false)}
        >
          <PanelLeftClose />
        </button>
        <div className="profile">
          <Avatar name={user.fullName} />
          <strong>{user.fullName}</strong>
          <small>
            @{user.username} · {roles[role]}
          </small>
        </div>
        <nav>
          {access[role].map((p) => {
            const Icon = icons[p]
            return (
              <a
                key={p}
                href={p}
                aria-current={path === p ? 'page' : undefined}
                onClick={(e) => {
                  e.preventDefault()
                  go(p)
                }}
              >
                <Icon size={20} />
                {pages[p]}
              </a>
            )
          })}
        </nav>
        <footer>
          {demo ? (
            <span>
              <WifiOff size={16} /> Offline preview
            </span>
          ) : (
            <>
              <span>
                <i className={'dot ' + (state.error ? 'warn' : '')} />
                {state.error
                  ? 'Sync interrupted'
                  : state.time
                    ? 'Synced ' +
                      state.time.toLocaleTimeString('en-GB', {
                        hour: '2-digit',
                        minute: '2-digit',
                      })
                    : 'Connecting…'}
              </span>
              <button onClick={sync} disabled={state.loading || busy}>
                <RefreshCw size={16} />
                Sync Now
              </button>
            </>
          )}
          <button onClick={logout}>
            <LogOut size={18} />
            Sign Out
          </button>
        </footer>
      </aside>
      <main className="canvas">
        {demo && (
          <div className="demo">
            <WifiOff size={16} />
            <strong>Demo Mode</strong>
            <span>Offline · Changes stay in this preview</span>
            <select
              aria-label="Preview role"
              value={role}
              onChange={(e) => switchRole(e.target.value as Role)}
            >
              {Object.entries(roles).map(([k, r]) => (
                <option key={k} value={k}>
                  {r}
                </option>
              ))}
            </select>
          </div>
        )}
        <header className="pageTitle">
          <button
            aria-label="Open menu"
            className="icon mobile"
            onClick={() => toggle(true)}
          >
            <Menu />
          </button>
          <h1>{pages[path]}</h1>
          <span>
            <CalendarDays size={17} />
            {date}
          </span>
        </header>
        {state.error && (
          <div className="error" role="alert">
            {data ? 'Refresh failed. Showing the last synced data. ' : ''}
            {state.error} <button onClick={sync}>Retry</button>
          </div>
        )}
        {!data && !state.error && (
          <div className="panel blank" role="status">
            Loading your workspace…
          </div>
        )}
        {data && (
          <Context.Provider
            value={{
              ...s,
              data,
              go,
              sync,
              revision,
              notify,
              toast,
              write,
              busy,
            }}
          >
            {path === '/' ? (
              <Overview />
            ) : path === '/orders' ? (
              <Orders />
            ) : path === '/appointments' ? (
              <Appointments />
            ) : path === '/customers' ? (
              <Customers />
            ) : (
              <Staff />
            )}
          </Context.Provider>
        )}
        {toast && (
          <div role="status" className="toast global">
            <Check size={18} />
            {toast}
          </div>
        )}
      </main>
    </div>
  )
}
