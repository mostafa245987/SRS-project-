# AutoCare Web Dashboard

Standalone React + Vite + TypeScript application. Only Express connects to MySQL. The web app and Flutter must use the same API instance and live accounts to see shared data.

## Run locally

Use three separate PowerShell terminals. These commands assume the existing MySQL service, server environment, Flutter SDK and authorized Android USB device are already configured. Use Node 22.12+ or a compatible newer LTS for the dashboard. Dependencies are already installed here. On a clean copy run `npm ci` once in the dashboard directory.

**Terminal 1 — API**

```powershell
Set-Location 'C:\College\semester 5\SRS\Project\SERVER'
npm start
```

**Terminal 2 — dashboard**

```powershell
Set-Location 'C:\College\projects\AutoCare-Web-Dashboard'
npm run dev -- --host 127.0.0.1 --port 5173 --strictPort
```

Open [the dashboard](http://127.0.0.1:5173). To check the local proxy and database connection in a separate shell, run `Invoke-RestMethod http://127.0.0.1:5173/api/v1/health`. Expect `ok` and `connected`. No seed or schema change is required.

**Terminal 3 — Flutter on a single USB Android device**

```powershell
Set-Location 'C:\College\semester 5\SRS\Project\APP'
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:3000 tcp:3000
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

The USB reverse applies to development only. If several Android devices are connected, select the same serial with adb's `-s` and Flutter's `-d` options.

## Data and permissions

All paths below are relative to **`/api/v1`**. Live sign-in sends `POST /auth/login` with username and password. The server returns a user and a signed, three-segment token. The dashboard holds it in memory and sends `Authorization: Bearer <token>`. Reloading or signing out clears the session. Invalid responses, timeouts, and network failures leave sign-in closed. Authenticated 401 responses end the session.

| Roles | Methods and paths |
|---|---|
| Advisor and customer | `GET /appointments`, `POST /appointments`, `GET /service-types`, `GET /vehicles/:vehicleId/history`, `GET /service-orders/:id/details`, `GET /service-orders/:id/invoice` |
| Advisor | `GET /advisor/orders`, `GET /advisor/technicians`, `GET /advisor/intake-options`, `GET /advisor/customers?includeInactive=true` with optional `&q=...`, `PATCH /advisor/customers/:customerId`, `POST /advisor/customers/:customerId/activation-token`, `POST /advisor/customers/:customerId/deactivate` |
| Advisor | `PUT /service-orders/:id/assignment`, `PUT /service-orders/:id/estimate`, `PATCH /service-orders/:id/estimated-completion`, `POST /service-orders/:id/cancel`, `POST /service-orders/:id/deliver` |
| Advisor and technician | `POST /service-orders/:id/resume` |
| Technician | `GET /technician/orders`, `GET /technician/orders/:id/work`, `PATCH /technician/orders/:id/items/:itemId`, `POST /technician/orders/:id/work-logs`, `PATCH /service-orders/:id/status`, `POST /service-orders/:id/complete` |
| Technician, optional | `GET` and `POST` on `/technician/orders/:id/engine-diagnostics/demo` or `/technician/orders/:id/obd-diagnostics/demo`. On a missing local route, try `GET` and `POST` on `/technician/diagnostics-demo/engine` or `/technician/diagnostics-demo/obd` |
| Customer | `GET /customer/vehicles`, `POST /service-orders/:id/estimate/decision` |
| Admin | `GET /admin/overview`, `GET /admin/employees`, `POST /admin/employees`, `PATCH /admin/employees/:employeeId` |

- Every role has `/`. Advisors have `/orders`, `/customers` and `/appointments`. Technicians have `/orders` for assignments. Customers have `/orders` and `/appointments` for their own vehicles. Only Admin has `/admin/users`.
- The existing API reserves customer management and staff-facing history for advisors. Customer search returns at most 100 records per query. An advisor may issue an activation code for an active customer without a linked login. The owner completes activation on mobile. The server exposes no customer reactivation endpoint.
- Admin may see aggregate orders and overdue pickups. There is no Admin full order list. The staff editor locks the signed-in admin's role and status and excludes both fields from their PATCH. The existing server update handler does not independently block self-demotion or self-deactivation. Enforce this at the API before broader rollout.
- The status strip shows the current workflow stage. No historical timestamps are inferred. Technician start needs an approved estimate. Pending estimate decisions and revisions include the server revision and hash. Handover requires a completed order, a paid invoice with zero remaining balance, and confirmation. The dashboard never simulates a payment.
- The optional sensor tools use server-provided fictional readings for in-service work only. They require a manual run and a separate append action. The technician reviews and explicitly saves the log. Enabling the models belongs to the server operator.
- Order completion is (completed + delivered) divided by the visible order total, including cancellations. Activity counts use order receipt and requested booking dates. Technicians see assigned pickup estimates and Admin sees overdue pickup estimates. The calendar uses booked visits and authorized active pickup estimates. Workshop dates follow the app's fixed UTC+02 clock.
- A successful live write starts a fresh read immediately, including open details. The dashboard refreshes on focus, visibility restoration, manual sync and every 15 seconds when visible. Session generation checks and cancellation guard late replies. Flutter receives committed changes on its next fetch. There is no push channel to force an already open mobile screen to redraw.
- **Preview Offline Demo** runs in memory with fictional records, no polling and no API client. Changing roles preserves the same demo workshop. Sign out to reset it. Load the app assets first. A cold start without the site or local web server is outside the scope of this preview.

## Netlify

Use this directory alone as the site root. It includes the build settings and headers in `netlify.toml`. Leave `VITE_API_BASE_URL` empty. Set `RAILWAY_API_ORIGIN` to the bare HTTPS API origin in the Netlify build environment and rebuild. Never put credentials or tokens in Vite variables. The postbuild script generates the forced `/api/*` proxy before the SPA fallback in `dist/_redirects`. Without the build variable the SPA fallback is the only rule. A local build made without this variable cannot proxy a deployed API by itself.

Local Vite dev and preview proxy `/api` to `VITE_API_TARGET`, defaulting to `http://127.0.0.1:3000`. A direct HTTPS origin in `VITE_API_BASE_URL` bypasses both proxies and requires the upstream to allow browser CORS for this site. Supply an origin without an API path. Same-origin mode avoids this requirement.

## Verification

```powershell
Set-Location 'C:\College\projects\AutoCare-Web-Dashboard'
npm test
npm run build
npm run visual
```

Vitest exercises the live client with controlled responses. A separate HTTP test uses a real Vite proxy and synthetic loopback upstream. No test targets a workshop database. The visual script starts a production preview on loopback port 4174, launches installed Edge headlessly, blocks API and external traffic, and checks for zero requests during demo interactions. Set `BROWSER_PATH` to use another installed Chromium executable.

For a live acceptance check, use approved disposable accounts and an isolated API shared by both clients. Book on mobile, focus the dashboard and compare the appointment number. Change an assigned order's pickup time on the web and refresh the owner's mobile order. Save a technician log and confirm it stays private on the customer view. Avoid changing existing workshop records.

## File inventory

- Root — `.env.example`, `.gitignore`, `README.md`, `index.html`, `netlify.toml`, `package.json`, `package-lock.json`, `tsconfig.json`, `vite.config.ts`
- `src/` — `api.ts`, `App.tsx`, `autocare.png`, `demo.ts`, `domain.ts`, `favicon.png`, `main.tsx`, `Operations.tsx`, `Orders.tsx`, `Overview.tsx`, `styles.css`, `ui.tsx`
- `scripts/` — `generate-redirects.mjs`, `visual.mjs`
- `tests/` — `dashboard.test.tsx`, `redirects.test.ts`, `setup.ts`, `transport.test.ts`
- `evidence/` — `login.png`, `overview.png`, `orders.png`, `order-detail.png`, `appointments.png`, `booking.png`, `customers.png`, `admin.png`, `technician.png`, `customer.png`, `mobile.png`, `mobile-orders.png`, `narrow-drawer.png`
- Local generated directories — `node_modules/` for dependencies, `dist/` for the production bundle, and ignored `.local/` for temporary caches, logs, `check.cjs` and protected-folder manifests. Only `dist/` is the site publish directory.
