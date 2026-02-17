import { chromium } from 'playwright'

const base = 'http://localhost:4000'
const browser = await chromium.launch({ headless: true })
const context = await browser.newContext({ viewport: { width: 1440, height: 900 } })
const page = await context.newPage()

const assert = (cond, msg) => {
  if (!cond) throw new Error(msg)
}

await page.goto(`${base}/client`, { waitUntil: 'networkidle' })

const cssOk = await page.evaluate(async () => {
  const css = Array.from(document.styleSheets)
  return css.some((s) => (s.href || '').includes('/assets/app.css'))
})
assert(cssOk, 'Client: app.css not loaded')

const clientFocusCount = await page.locator('#client-focus-strip .focus-card').count()
assert(clientFocusCount === 4, `Client: expected 4 focus cards, got ${clientFocusCount}`)

const contextNavCount = await page.locator('#client-context-nav a').count()
assert(contextNavCount >= 4, `Client: context nav links missing (${contextNavCount})`)

const clientChartVisible = await page.locator('#client-demand-chart .area-chart').isVisible()
assert(clientChartVisible, 'Client: demand chart not visible')

const fontFamily = await page.evaluate(() => getComputedStyle(document.body).fontFamily)
assert(fontFamily.toLowerCase().includes('noto serif'), `Client: unexpected font ${fontFamily}`)

await page.click('#client-next-available')

await page.screenshot({ path: 'tmp-client-ux.png', fullPage: true })

await page.fill('#client-customer-name', 'UX Smoke User')
await page.fill('#client-customer-email', 'ux-smoke@example.com')
await page.click('button[id^="client-slot-"]:not([disabled])')
await page.click('#client-booking-submit')
await page.waitForTimeout(700)

const flash = await page.locator('#flash-info').isVisible()
assert(flash, 'Client: booking confirmation flash not visible')

await page.goto(`${base}/admin/login`, { waitUntil: 'networkidle' })
await page.fill('#admin-login-email', 'admin@resort.com')
await page.fill('#admin-login-password', 'admin123')
await page.click('#admin-login-submit')
await page.waitForURL('**/admin/bookings')

const adminFocusCount = await page.locator('#admin-focus-strip .focus-card').count()
assert(adminFocusCount === 4, `Admin: expected 4 focus cards, got ${adminFocusCount}`)

const checkinQueueVisible = await page.locator('#admin-checkin-queue').isVisible()
assert(checkinQueueVisible, 'Admin: check-in queue not visible')

const chartVisible = await page.locator('#admin-demand-chart .area-chart').isVisible()
assert(chartVisible, 'Admin: area chart not visible')

await page.screenshot({ path: 'tmp-admin-ux.png', fullPage: true })

const exportHref = await page.getAttribute('#admin-export-day-link', 'href')
assert(exportHref?.includes('scope=day'), `Admin: export day href invalid (${exportHref})`)

console.log('UX smoke check: PASS')
console.log(`Client focus cards: ${clientFocusCount}`)
console.log(`Admin focus cards: ${adminFocusCount}`)
console.log(`Body font: ${fontFamily}`)

await browser.close()
