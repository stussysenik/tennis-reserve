const { test, expect } = require('@playwright/test')

test.describe('Client Booking Page', () => {
  test('renders hero and main sections', async ({ page }) => {
    await page.goto('/client')
    await expect(page.getByRole('heading', { name: /Tak co, zahrajem/i })).toBeVisible()
    await expect(page.getByText(/Volne casy/i)).toBeVisible()
    await expect(page.getByText(/Kde hrajeme/i)).toBeVisible()
    await expect(page.getByText(/Rezervace/i).first()).toBeVisible()
    await expect(page.locator('h2', { hasText: 'Dnes' })).toBeVisible()
  })

  test('displays all three suites in schedule', async ({ page }) => {
    await page.goto('/client')
    await expect(page.getByRole('heading', { name: 'Royal Glass Court' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Garden Clay Pavilion' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Coastal Hard Suite' })).toBeVisible()
  })

  test('suite selection updates reservation form', async ({ page }) => {
    await page.goto('/client')

    // Default should be Royal Glass Court
    const suiteInput = page.locator('input[readonly]').first()
    await expect(suiteInput).toHaveValue('Royal Glass Court')

    // Click Garden Clay Pavilion
    await page.getByRole('button', { name: /Garden Clay Pavilion/i }).click()
    await expect(suiteInput).toHaveValue('Garden Clay Pavilion')

    // Court dropdown should update
    await expect(page.locator('select[name="booking[court]"]')).toContainText('Court III')

    // Click Coastal Hard Suite
    await page.getByRole('button', { name: /Coastal Hard Suite/i }).click()
    await expect(suiteInput).toHaveValue('Coastal Hard Suite')
    await expect(page.locator('select[name="booking[court]"]')).toContainText('Court V')
  })

  test('schedule grid shows time slots 06:00 to 21:30', async ({ page }) => {
    await page.goto('/client')
    await expect(page.getByText('06:00').first()).toBeVisible()
    await expect(page.getByText('12:00').first()).toBeVisible()
    await expect(page.getByText('21:30').first()).toBeVisible()
  })

  test('clicking a time slot on schedule updates the form', async ({ page }) => {
    await page.goto('/client')

    // Click an available (not disabled) slot button in the schedule
    const availableSlot = page
      .locator('[phx-click="select_time"]:not([disabled])', { hasText: 'Volny' })
      .first()
    await expect(availableSlot).toBeVisible()
    await availableSlot.click()
    await page.waitForTimeout(300)

    // The time slot input should be updated
    const timeInput = page.locator('input[readonly]').nth(1)
    const value = await timeInput.inputValue()
    expect(value).toMatch(/\d{2}:\d{2}:\d{2}/)
  })

  test('booking form submission creates a booking', async ({ page }) => {
    await page.goto('/client')

    // Select Coastal Hard Suite to use a fresh suite
    await page.getByRole('button', { name: /Coastal Hard Suite/i }).click()
    await page.waitForTimeout(300)

    // Select an available (not disabled) slot
    const availableSlot = page
      .locator('[phx-click="select_time"]:not([disabled])', { hasText: 'Volny' })
      .first()
    await availableSlot.click()
    await page.waitForTimeout(300)

    // Get the initial booking count
    const metricStrongs = page.locator('.metric-row strong')
    const initialCount = parseInt(await metricStrongs.first().textContent(), 10)

    // Fill the form
    await page.fill('input[name="booking[name]"]', 'Test Player')
    await page.fill('input[name="booking[email]"]', 'test@example.com')
    await page.selectOption('select[name="booking[duration]"]', '60')

    // Submit
    await page.click('button[type="submit"]')
    await page.waitForTimeout(1500)

    // Total Bookings should increase by 1
    await expect(metricStrongs.first()).toHaveText(String(initialCount + 1))
  })

  test('court selector changes court within suite', async ({ page }) => {
    await page.goto('/client')

    const courtSelect = page.locator('select[name="booking[court]"]')
    await expect(courtSelect).toBeVisible()

    // Select Court II via dispatchEvent to trigger phx-change
    await courtSelect.selectOption('c2')
    await courtSelect.dispatchEvent('input')
    await page.waitForTimeout(500)

    // Verify the option is selected
    await expect(courtSelect).toHaveValue('c2')
  })

  test('duration selector offers 60, 90, 120 min', async ({ page }) => {
    await page.goto('/client')

    const durationSelect = page.locator('select[name="booking[duration]"]')
    const options = durationSelect.locator('option')
    await expect(options).toHaveCount(3)
    await expect(options.nth(0)).toHaveText('60 min')
    await expect(options.nth(1)).toHaveText('90 min')
    await expect(options.nth(2)).toHaveText('120 min')
  })

  test('admin console link is present', async ({ page }) => {
    await page.goto('/client')
    const adminLink = page.getByRole('link', { name: /Admin console/i })
    await expect(adminLink).toBeVisible()
    await expect(adminLink).toHaveAttribute('href', '/admin/bookings')
  })
})

test.describe('Admin Login', () => {
  test('login page renders', async ({ page }) => {
    await page.goto('/admin/login')
    await expect(page.getByRole('heading', { name: /Dobry den/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /Prihlasit/i })).toBeVisible()
  })

  test('invalid credentials stay on login page', async ({ page }) => {
    await page.goto('/admin/login')
    await page.fill('input[name="admin[email]"]', 'wrong@email.com')
    await page.fill('input[name="admin[password]"]', 'wrongpass')
    await page.click('button:has-text("Prihlasit")')
    await page.waitForTimeout(500)

    // Should remain on login page (not redirect to admin/bookings)
    expect(page.url()).toContain('/admin/login')
    await expect(page.getByRole('heading', { name: /Dobry den/i })).toBeVisible()
  })

  test('valid credentials redirect to admin bookings', async ({ page }) => {
    await page.goto('/admin/login')
    await page.fill('input[name="admin[email]"]', 'admin@resort.com')
    await page.fill('input[name="admin[password]"]', 'admin123')
    await page.click('button:has-text("Prihlasit")')

    await page.waitForURL('**/admin/bookings')
    await expect(page.getByRole('heading', { name: /Vse pod kontrolou/i })).toBeVisible()
  })

  test('unauthenticated access redirects to login', async ({ page }) => {
    await page.goto('/admin/bookings')
    await page.waitForURL('**/admin/login')
    // Should land on login page
    await expect(page.getByRole('heading', { name: /Dobry den/i })).toBeVisible()
  })
})

test.describe('Admin Panel', () => {
  test.beforeEach(async ({ page }) => {
    // Login as admin
    await page.goto('/admin/login')
    await page.fill('input[name="admin[email]"]', 'admin@resort.com')
    await page.fill('input[name="admin[password]"]', 'admin123')
    await page.click('button:has-text("Prihlasit")')
    await page.waitForURL('**/admin/bookings')
  })

  test('admin dashboard renders all sections', async ({ page }) => {
    await expect(page.getByRole('heading', { name: /Vse pod kontrolou/i })).toBeVisible()
    await expect(page.getByText('Prichody')).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Blokovani' })).toBeVisible()
    await expect(page.getByText('Rozvrh')).toBeVisible()
  })

  test('displays all three suites in schedule', async ({ page }) => {
    await expect(page.getByRole('heading', { name: 'Royal Glass Court' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Garden Clay Pavilion' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Coastal Hard Suite' })).toBeVisible()
  })

  test('blocking a slot toggles it to blocked state', async ({ page }) => {
    // Find a Volny slot and click it
    const openSlot = page.locator('[phx-click="toggle_block"]', { hasText: 'Volny' }).first()
    await openSlot.click()
    await page.waitForTimeout(500)

    // Should now show as Blocked
    const blockedSlots = page.locator('.slot.admin.blocked')
    const count = await blockedSlots.count()
    expect(count).toBeGreaterThanOrEqual(1)
  })

  test('unblocking a blocked slot returns it to open', async ({ page }) => {
    // First block a slot
    const openSlot = page.locator('[phx-click="toggle_block"]', { hasText: 'Volny' }).first()
    await openSlot.click()
    await page.waitForTimeout(500)

    // Now click the blocked slot to unblock
    const blockedSlot = page.locator('.slot.admin.blocked').first()
    await blockedSlot.click()
    await page.waitForTimeout(500)

    // It should be open again
    await expect(
      page.locator('[phx-click="toggle_block"]', { hasText: 'Volny' }).first(),
    ).toBeVisible()
  })

  test('sign out button is visible and functional', async ({ page }) => {
    const signOutBtn = page.locator('button:has-text("Odhlasit")')
    await expect(signOutBtn).toBeVisible()

    // Submit the sign out form
    await signOutBtn.click()
    await page.waitForTimeout(2000)

    // After sign out, session is cleared — should no longer be on admin/bookings
    const url = page.url()
    expect(url).not.toContain('/admin/bookings')
  })

  test('client view link navigates correctly', async ({ page }) => {
    const clientLink = page.getByRole('link', { name: /Klientsky pohled/i })
    await expect(clientLink).toBeVisible()
    await expect(clientLink).toHaveAttribute('href', '/client')
  })
})

test.describe('End-to-End Booking Flow', () => {
  test('full flow: book on client, verify on admin, mark arrived', async ({ page }) => {
    // Step 1: Make a booking on client
    await page.goto('/client')

    // Select Garden Clay Pavilion and an available time slot
    await page.getByRole('button', { name: /Garden Clay Pavilion/i }).click()
    await page.waitForTimeout(300)
    const availableSlot = page
      .locator('[phx-click="select_time"]:not([disabled])', { hasText: 'Volny' })
      .first()
    await availableSlot.click()
    await page.waitForTimeout(300)

    // Get initial count
    const metricStrongs = page.locator('.metric-row strong')
    const initialCount = parseInt(await metricStrongs.first().textContent(), 10)

    await page.fill('input[name="booking[name]"]', 'E2E Test User')
    await page.fill('input[name="booking[email]"]', 'e2e@test.com')
    await page.selectOption('select[name="booking[duration]"]', '60')
    await page.click('button[type="submit"]')
    await page.waitForTimeout(1500)

    // Verify booking count went up
    await expect(metricStrongs.first()).toHaveText(String(initialCount + 1))

    // Step 2: Login to admin
    await page.goto('/admin/login')
    await page.fill('input[name="admin[email]"]', 'admin@resort.com')
    await page.fill('input[name="admin[password]"]', 'admin123')
    await page.click('button:has-text("Prihlasit")')
    await page.waitForURL('**/admin/bookings')

    // Step 3: Verify booking in arrivals ledger
    await expect(page.getByText('E2E Test User').first()).toBeVisible()

    // Step 4: Mark as arrived (click the first "Oznacit prichod" button)
    await page.getByRole('button', { name: 'Oznacit prichod' }).first().click()
    await page.waitForTimeout(500)
    await expect(page.getByRole('button', { name: 'Dorazil', exact: true }).first()).toBeVisible()
  })

  test('blocked slots show on client view', async ({ page }) => {
    // Login as admin and block a slot
    await page.goto('/admin/login')
    await page.fill('input[name="admin[email]"]', 'admin@resort.com')
    await page.fill('input[name="admin[password]"]', 'admin123')
    await page.click('button:has-text("Prihlasit")')
    await page.waitForURL('**/admin/bookings')

    // Block the first open slot
    const openSlot = page.locator('[phx-click="toggle_block"]', { hasText: 'Volny' }).first()
    await openSlot.click()
    await page.waitForTimeout(500)

    // Go to client and verify the block appears
    await page.goto('/client')
    await page.waitForTimeout(1000)
    await expect(page.locator('.slot.blocked').first()).toBeVisible()
  })
})

test.describe('Navigation', () => {
  test('root redirects to /client', async ({ page }) => {
    await page.goto('/')
    await page.waitForURL('**/client')
    await expect(page.getByRole('heading', { name: /Tak co, zahrajem/i })).toBeVisible()
  })
})
