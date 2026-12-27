import { expect, test } from '../app'

// Contractors only ever get a raise: from a cycle, for their rating, country
// and department, or by hand.

test('11 · a contractor only gets a raise, by hand or from a cycle: no promotion, RSUs or variable pay', async ({ app, page }) => {
  await app.openEmployee('Noah Wilson')
  await app.button('Record pay change').click()
  await expect(page.getByRole('radio')).toHaveText([/^Annual raise/, /^Correction/])
  await app.button('Cancel').click()

  await app.openRules()
  await app.typeDefaults()
  await app.openCountry('United States')
  await app.button('Import from the default').click()
  await app.page.getByLabel('United States rating 10 raise').fill('20')
  await app.addOverride({ rating: 10, departments: ['Engineering'], raise: 25, variablePay: 9_000, rsus: 12_000 })
  await app.saveOverride()
  await app.addOverride({ rating: 10, departments: ['Design'], variablePay: 9_000, rsus: 12_000 })
  await app.saveOverride()
  await app.applyRules()

  await app.openReview()
  // Sophia, full-time and also rated 10, gets both amounts.
  await app.team('United States', 'Design')
  await expect(app.row('Sophia Davis')).toContainText('+20%')
  await expect(app.row('Sophia Davis')).toContainText('+$12,000')
  await app.team('United States', 'Engineering')
  await expect(app.row('Noah Wilson')).toContainText('Contractor: raise only')
  // Rating, no promotion; pay and raise; no RSUs held, no new ones, no variable pay.
  await expect(app.row('Noah Wilson')).toContainText('10—$125,200.81+25%$156,501.01———')
  // The default's raise in India.
  await app.team('India', 'Product')
  await expect(app.row('Rahul Verma')).toContainText('Contractor: raise only8—')
  await expect(app.row('Rahul Verma')).toContainText('+11%')

  await app.publish('FY 2026–27')
  await app.openEmployee('Noah Wilson')
  await expect(app.history().nth(1)).toContainText('Annual raiseUpcomingFY 2026–27 cycleSenior Software Engineer$156,501.01+25.0%——')
})
