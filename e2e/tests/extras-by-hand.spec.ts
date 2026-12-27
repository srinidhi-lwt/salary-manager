import { expect, test } from '../app'

// RSUs and variable pay outside a cycle, for a full-time employee.

test('12 · HR adds RSUs by hand: they add up, and the salary stays', async ({ app, page }) => {
  await app.openEmployee('Emily Carter')
  for (const [rsus, held] of [['5000', '$5,000'], ['2500', '$7,500']]) {
    await app.button('Record pay change').click()
    await page.getByRole('radio', { name: /^RSUs/ }).click()
    await page.getByLabel('RSUs to add, by value (USD)').fill(rsus)
    await expect(page.getByTestId('pay-change-line')).toContainText(`→ ${held}`)
    await app.button('Save changes').click()
    await expect(page.getByRole('dialog')).toBeHidden()
  }

  await expect(page.getByText('From 2 grants · not in the salary')).toBeVisible()
  await expect(app.history().nth(1)).toContainText('1 Dec 2026RSU grantSenior Software Engineer$206,233.36——$2,500')
  await expect(app.history().nth(3)).toContainText('Annual raiseCurrent')

  await page.goto('/pay-changes?reason=rsu_grant')
  await expect(page.getByTestId('changes-count')).toHaveText('2 changes')
  await expect(app.row('Emily Carter').first()).toContainText('+$2,500 RSUs')
})

test('13 · HR gives variable pay by hand: it shows on its own, and the salary stays', async ({ app, page }) => {
  await app.openEmployee('Emily Carter')
  await app.button('Record pay change').click()
  await page.getByRole('radio', { name: /^Variable pay/ }).click()
  await page.getByLabel('Variable pay to add (USD)').fill('4000')
  await expect(page.getByTestId('pay-change-line')).toContainText('→ $4,000')
  await app.button('Save changes').click()
  await expect(page.getByRole('dialog')).toBeHidden()

  await expect(page.getByText('Last given 1 Dec 2026 · not in the salary')).toBeVisible()
  await expect(app.history().nth(1)).toContainText('1 Dec 2026Variable paySenior Software Engineer$206,233.36—$4,000—')
  await expect(app.history().nth(2)).toContainText('Annual raiseCurrent')

  await page.goto('/pay-changes?reason=variable_pay')
  await expect(page.getByTestId('changes-count')).toHaveText('1 change')
  await expect(app.row('Emily Carter')).toContainText('+$4,000')
})
