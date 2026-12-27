import { defineConfig, devices } from '@playwright/test'

// Ports of their own, so the app you have open is never touched.
const API_PORT = '3190'
const WEB_PORT = '5190'
const env = { ...process.env, API_PORT, API_TARGET: `http://127.0.0.1:${API_PORT}` } as Record<string, string>

export default defineConfig({
  testDir: './tests',
  // One at a time: every test starts by resetting the one database.
  workers: 1,
  fullyParallel: false,
  // Enough for a watched test too: its pauses count towards the limit.
  timeout: 30_000,
  forbidOnly: !!process.env.CI,
  // A test that only passes the second time is broken.
  retries: 0,
  reporter: process.env.CI ? [['list'], ['html', { open: 'never' }]] : 'list',
  use: {
    ...devices['Desktop Chrome'],
    viewport: { width: 1440, height: 900 },
    baseURL: `http://127.0.0.1:${WEB_PORT}`,
    locale: 'en-GB',
    timezoneId: 'Asia/Kolkata',
    trace: 'retain-on-failure',
    launchOptions: { slowMo: Number(process.env.SLOW ?? 0) },
  },
  webServer: [
    { command: './start-api.sh', url: `http://127.0.0.1:${API_PORT}/up`, env, reuseExistingServer: false, timeout: 60_000 },
    {
      // The built screens, as they are when live.
      command: `npx vite build --outDir ../e2e/.build --emptyOutDir && npx vite preview --outDir ../e2e/.build --host 127.0.0.1 --port ${WEB_PORT} --strictPort`,
      cwd: '../frontend',
      url: `http://127.0.0.1:${WEB_PORT}`,
      env,
      reuseExistingServer: false,
      timeout: 60_000,
    },
  ],
})
