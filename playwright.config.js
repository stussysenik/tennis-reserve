const { defineConfig } = require('@playwright/test')

module.exports = defineConfig({
  testDir: './playwright/tests',
  timeout: 30_000,
  use: {
    baseURL: 'http://localhost:4000',
    headless: true,
    executablePath: '/snap/bin/chromium',
    viewport: { width: 1280, height: 720 },
  },
})
