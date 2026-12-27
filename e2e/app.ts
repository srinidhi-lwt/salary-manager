import { expect, test as base } from '@playwright/test'
import type { Locator, Page } from '@playwright/test'

export { expect }

const API = 'http://127.0.0.1:3190'

// The default rules used throughout: rating → raise % and, from 8 up, the
// promotion % added to it.
const DEFAULTS: [score: number, raise: number, promotion: number | null][] = [
  [6, 4, null],
  [7, 6, null],
  [8, 11, 6],
  [9, 16, 6],
  [10, 22, 6],
]

type Override = { rating: number; departments?: string[]; raise?: number; variablePay?: number; rsus?: number }

// What HR does in the app, by the words on the screen.
export class App {
  constructor(readonly page: Page) {}

  // The 20 employees as they start: FY 2025–26 published, FY 2026–27 a draft.
  // 'none' leaves out every cycle, for planning them from the beginning.
  async reset(cycles: 'ready' | 'none' = 'ready') {
    const reply = await this.page.request.post(`${API}/e2e/reset${cycles === 'none' ? '?cycles=none' : ''}`)
    expect(reply.status()).toBe(204)
  }

  button = (name: string | RegExp) => this.page.getByRole('button', { name, exact: true })
  row = (text: string | RegExp) => this.page.getByRole('row').filter({ hasText: text })
  notice = (text: string) => this.page.getByRole('alert').filter({ hasText: text })
  stat = (label: string) => this.page.getByTestId(`stat-${label}`)

  async choose(box: Locator, option: string | RegExp) {
    await box.click()
    await this.page.getByRole('option', { name: option }).click()
  }

  async planCycle(name: string) {
    await this.page.goto('/cycles')
    await this.button('Plan next appraisal').click()
    await this.choose(this.page.getByRole('combobox', { name: 'Financial year' }), name)
    await this.button('Create draft').click()
    await expect(this.page.getByRole('heading', { name: `${name} appraisal cycle` })).toBeVisible()
  }

  async openCycle(name = 'FY 2026–27') {
    await this.page.goto('/cycles')
    await this.page.getByRole('link', { name, exact: true }).click()
    await expect(this.page.getByRole('heading', { name: `${name} appraisal cycle` })).toBeVisible()
  }

  async openRules(name?: string) {
    await this.openCycle(name)
    await this.button(/^(Set|See its) appraisal rules$/).click()
    await expect(this.page.getByRole('heading', { name: 'Appraisal rules' })).toBeVisible()
  }

  async typeDefaults() {
    await this.button('Open: Add the default rule').click()
    for (const [score, raise, promotion] of DEFAULTS) {
      await this.page.getByLabel(`Rating ${score} raise`).fill(String(raise))
      if (promotion !== null) await this.page.getByLabel(`Rating ${score} promotion adds`).fill(String(promotion))
    }
  }

  openCountry = (name: string) => this.page.getByRole('tab', { name: new RegExp(`^${name}`) }).click()

  async addOverride({ rating, departments = [], raise, variablePay, rsus }: Override) {
    await this.button('Open: Add a rule override').click()
    await this.choose(this.page.getByRole('combobox', { name: 'Rating' }), new RegExp(`^${rating} ·`))
    if (departments.length) {
      // This list stays open while several are picked.
      await this.page.getByRole('combobox', { name: 'Departments' }).click()
      for (const department of departments) await this.page.getByRole('option', { name: department }).click()
      await this.page.keyboard.press('Escape')
    }
    if (raise !== undefined) await this.page.getByLabel('Raise', { exact: true }).fill(String(raise))
    if (variablePay !== undefined) await this.page.getByLabel('Variable pay', { exact: true }).fill(String(variablePay))
    if (rsus !== undefined) await this.page.getByLabel('RSUs', { exact: true }).fill(String(rsus))
  }

  saveOverride = () => this.button('+ Add rule override').click()

  // Apply, read the rules back, save.
  async applyRules() {
    await this.button('Apply rules').click()
    await this.button('Save rules').click()
    await expect(this.page.getByTestId('pending')).toHaveText('✓ All applied')
  }

  async setDefaults(name?: string) {
    await this.openRules(name)
    await this.typeDefaults()
    await this.applyRules()
  }

  async openReview(name?: string) {
    await this.openCycle(name)
    await this.button(/^(Review|Pay changes)$/).click()
  }

  // One country and department on the review page.
  async team(country: string, department: string) {
    await this.page.getByRole('tab', { name: new RegExp(`^${country}`) }).click()
    await this.button(new RegExp(`^${department} ·`)).click()
    await expect(this.page.getByRole('table', { name: `${country} · ${department}` })).toBeVisible()
    await expect(this.page.getByTestId('review-loading')).toBeHidden()
  }

  async publish(name: string) {
    await this.button('Publish cycle').click()
    await this.button('Yes, publish').click()
    await expect(this.notice(`${name} published`)).toBeVisible()
  }

  async openEmployee(name: string) {
    await this.page.goto(`/?q=${encodeURIComponent(name)}`)
    await this.page.getByRole('link', { name, exact: true }).click()
    await expect(this.page.getByRole('heading', { name })).toBeVisible()
  }

  history = () => this.page.getByRole('table', { name: 'Pay history' }).getByRole('row')
}

export const test = base.extend<{ app: App }>({
  app: async ({ page }, use) => {
    // The same day in the browser as on the server.
    await page.clock.setFixedTime('2026-12-23T10:00:00+05:30')
    const app = new App(page)
    await app.reset()
    await use(app)
  },
})
