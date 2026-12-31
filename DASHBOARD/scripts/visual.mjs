import { preview } from 'vite'
import { chromium } from 'playwright-core'
import { mkdirSync } from 'node:fs'
import assert from 'node:assert/strict'
mkdirSync('evidence', { recursive: true })
const server = await preview({
  preview: { host: '127.0.0.1', port: 4174, strictPort: true },
})
let browser
try {
  browser = await chromium.launch({
    executablePath:
      process.env.BROWSER_PATH ||
      'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
    headless: true,
    args: [
      '--disable-background-networking',
      '--disable-breakpad',
      '--disable-crash-reporter',
    ],
  })
  const page = await browser.newPage({
    viewport: { width: 1440, height: 1070 },
    reducedMotion: 'reduce',
  })
  page.setDefaultTimeout(5000)
  const errors = [],
    requests = []
  page.on('pageerror', (e) => errors.push(e.message))
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text())
  })
  await page.route('**/*', (r) => {
    const u = new URL(r.request().url())
    if (
      u.origin !== 'http://127.0.0.1:4174' ||
      u.pathname.startsWith('/api/')
    ) {
      errors.push(u.pathname)
      return r.abort()
    }
    return r.continue()
  })
  await page.goto('http://127.0.0.1:4174/', { waitUntil: 'networkidle' })
  const snap = async (name) => {
    await page.evaluate(() => document.fonts.ready)
    await page.waitForTimeout(240)
    assert(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
      name + ' overflow',
    )
    await page.screenshot({ path: 'evidence/' + name + '.png', fullPage: name === 'mobile' || name === 'overview' })
    console.log(name)
  }
  const click = (name, role = 'button') =>
    page.getByRole(role, { name, exact: true }).first().click()
  const change = async (value) => {
    await page.getByLabel('Preview role').selectOption(value)
    await page.locator('.listing, .overview').first().waitFor()
  }
  await snap('login')
  page.on('request', (r) => requests.push(new URL(r.url()).pathname))
  await click('Preview Offline Demo')
  await page.locator('.recharts-bar-rectangle').first().waitFor()
  await snap('overview')
  await page.locator('.week .event').first().click()
  await click('Service Orders', 'link')
  await page.locator('tbody tr').first().waitFor()
  await snap('orders')
  await page.locator('tbody button').first().click()
  await page.getByText('Cancel order').waitFor()
  await snap('order-detail')
  await click('Close')
  await click('Appointments', 'link')
  await snap('appointments')
  await click('New appointment')
  await snap('booking')
  await click('Close')
  await click('Customers', 'link')
  await snap('customers')
  await change('ADMIN')
  await click('Staff & Roles', 'link')
  await snap('admin')
  await change('TECHNICIAN')
  await click('Service Orders', 'link')
  await page
    .locator('tbody tr')
    .filter({ hasText: 'In service' })
    .first()
    .click()
  await page.getByText('Save work log').waitFor()
  await snap('technician')
  await click('Close')
  await change('CUSTOMER')
  await page.locator('tbody button').first().click()
  await snap('customer')
  await click('Close')
  await click('Overview', 'link')
  await change('SERVICE_ADVISOR')
  await page.setViewportSize({ width: 375, height: 812 })
  await snap('mobile')
  await click('Open menu')
  await click('Service Orders', 'link')
  await snap('mobile-orders')
  await page.setViewportSize({ width: 320, height: 568 })
  await page.locator('tbody button').first().click()
  await page.getByText('Cancel order').waitFor()
  await snap('narrow-drawer')
  await click('Cancel order')
  await page.getByLabel('Cancellation reason').fill('Offline test')
  await click('Confirm cancellation')
  await page.locator('dialog .CANCELLED').waitFor()
  await click('Close')
  await change('CUSTOMER')
  await page.locator('tbody tr').first().locator('.CANCELLED').waitFor()
  assert.deepEqual(errors, [])
  assert.deepEqual(requests, [])
  console.log(
    'Zero requests during demo, no browser errors or viewport overflow',
  )
} finally {
  await browser?.close()
  server.httpServer.closeAllConnections()
  server.httpServer.close()
}
