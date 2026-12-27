import { expect, test } from '../app'

// Contractors get the raise for their rating, country and department, and
// nothing else from a cycle. HR can still give them RSUs and
// variable pay by hand.

test('11 · a contractor gets the raise of their country and department, never the variable pay or RSUs beside it', async ({ app }) => {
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

test('12 · HR adds RSUs to a contractor by hand: they add up, and the salary stays', async ({ app, page }) => {
  await app.openEmployee('Noah Wilson')
  for (const [rsus, held] of [['5000', '$5,000'], ['2500', '$7,500']]) {
    await app.button('Record pay change').click()
    await page.getByRole('radio', { name: /^RSUs/ }).click()
    await page.getByLabel('RSUs to add, by value (USD)').fill(rsus)
    await expect(page.getByTestId('pay-change-line')).toContainText(`→ ${held}`)
    await app.button('Save changes').click()
    await expect(page.getByRole('dialog')).toBeHidden()
  }

  await expect(page.getByText('From 2 grants · not in the salary')).toBeVisible()
  await expect(app.history().nth(1)).toContainText('1 Dec 2026RSU grantSenior Software Engineer$125,200.81——$2,500')
  await expect(app.history().nth(3)).toContainText('Annual raiseCurrent')

  await page.goto('/pay-changes?reason=rsu_grant')
  await expect(page.getByTestId('changes-count')).toHaveText('2 changes')
  await expect(app.row('Noah Wilson').first()).toContainText('+$2,500 RSUs')
})

test('13 · HR gives a contractor variable pay by hand: it shows on its own, and the salary stays', async ({ app, page }) => {
  await app.openEmployee('Noah Wilson')
  await app.button('Record pay change').click()
  await page.getByRole('radio', { name: /^Variable pay/ }).click()
  await page.getByLabel('Variable pay to add (USD)').fill('4000')
  await expect(page.getByTestId('pay-change-line')).toContainText('→ $4,000')
  await app.button('Save changes').click()
  await expect(page.getByRole('dialog')).toBeHidden()

  await expect(page.getByText('Last given 1 Dec 2026 · not in the salary')).toBeVisible()
  await expect(app.history().nth(1)).toContainText('1 Dec 2026Variable paySenior Software Engineer$125,200.81—$4,000—')
  await expect(app.history().nth(2)).toContainText('Annual raiseCurrent')

  await page.goto('/pay-changes?reason=variable_pay')
  await expect(page.getByTestId('changes-count')).toHaveText('1 change')
  await expect(app.row('Noah Wilson')).toContainText('+$4,000')
})
