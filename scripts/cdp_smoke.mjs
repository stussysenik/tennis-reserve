import {chromium} from 'playwright'

const browser = await chromium.launch()
const context = await browser.newContext()
const page = await context.newPage()

await page.goto('http://localhost:4000/client')
const title = await page.title()
console.log('Title:', title)

const cdp = await context.newCDPSession(page)
await cdp.send('Performance.enable')
const metrics = await cdp.send('Performance.getMetrics')
console.log('Performance metrics sample:', metrics.metrics.slice(0, 5))

await browser.close()
