import { expect, test } from '../app'

// The yearly appraisal, as HR does it, on the 20 play employees. FY 2026–27
// has 17 in it: India 10, United States 7; two of them are contractors.

test('1 · plan a cycle: its ratings arrive and the page says who is in it', async ({ app, page }) => {
  await app.reset('none')
  await app.planCycle('FY 2026–27')

  await expect(app.notice('FY 2026–27 created as a draft')).toContainText('19 ratings from Performance management')
  await expect(app.stat('In this cycle')).toContainText('17of 19 rated')
  await expect(app.stat('Promoted')).toContainText('4')
  await expect(app.stat('Left out')).toContainText('2')
  await expect(app.stat('Contractors')).toContainText('2in this cycle · raise only')
  await expect(app.button('Review')).toBeDisabled() // no rules yet
  await expect(page.getByText('Draft', { exact: true })).toBeVisible()
})

test('2 · set the default rules: read back before saving, and still there after', async ({ app, page }) => {
  await app.openRules()
  await app.typeDefaults()
  await app.button('Apply rules').click()

  const readBack = page.getByRole('dialog', { name: 'Review FY 2026–27 rules before saving' })
  await expect(readBack.getByTestId('review-India').getByRole('row').nth(3)).toContainText('8every department11%')
  await app.button('Save rules').click()
  await expect(page.getByTestId('pending')).toHaveText('✓ All applied')

  await page.reload()
  await expect(page.getByLabel('Rating 10 raise')).toHaveValue('22')
  await expect(page.getByLabel('Rating 10 promotion adds')).toHaveValue(/^\+?6$/)
})

test('3 · override a rating in one country: variable pay and RSUs, for that country only', async ({ app }) => {
  await app.openRules()
  await app.typeDefaults()
  await app.openCountry('India')
  await app.addOverride({ rating: 10, variablePay: 400_000, rsus: 300_000 })
  await app.saveOverride()
  await app.applyRules()

  await app.openReview()
  await app.team('India', 'Product')
  // Kavya: 22% + 6% promoted, and both amounts.
  await expect(app.row('Kavya Iyer')).toContainText('+28%')
  await expect(app.row('Kavya Iyer')).toContainText('+₹3,00,000')
  await expect(app.row('Kavya Iyer')).toContainText('₹4,00,000')
  // Sophia is rated 10 too, in the other country: the raise, and three dashes.
  await app.team('United States', 'Design')
  await expect(app.row('Sophia Davis')).toContainText(/\+22%\$[\d,.]+———$/)
})

test('4 · import the default into a country and change one rating: the other country keeps the default', async ({ app, page }) => {
  await app.openRules()
  await app.typeDefaults()
  await app.openCountry('United States')
  await app.button('Import from the default').click()
  await page.getByLabel('United States rating 8 raise').fill('13')
  await expect(page.getByTestId('was-raise-8')).toHaveText('11%')
  await app.applyRules()

  await app.openReview()
  await app.team('United States', 'Engineering')
  await expect(app.row('Emily Carter')).toContainText('+13%')
  await app.team('India', 'Sales')
  await expect(app.row('Priya Nair')).toContainText('+17%') // 11% + 6% promoted
})

test('5 · override one department inside an imported country: the department wins', async ({ app, page }) => {
  await app.openRules()
  await app.typeDefaults()
  await app.openCountry('United States')
  await app.button('Import from the default').click()
  await page.getByLabel('United States rating 8 raise').fill('13')
  await app.addOverride({ rating: 8, departments: ['Engineering'], raise: 15 })
  await app.saveOverride()
  await app.applyRules()

  await app.openReview()
  await app.team('United States', 'Engineering')
  await expect(app.row('Emily Carter')).toContainText('+15%')
  await expect(app.row('Michael Johnson')).toContainText('+15%')
  // Rated 8 in another department: the country's own 13%.
  await app.team('United States', 'Product')
  await expect(app.row('Ava Thompson')).toContainText('+13%')
})

test('6 · review the plan: every team can be read, and nothing has changed yet', async ({ app, page }) => {
  await app.setDefaults()
  await app.openReview()

  await expect(page.getByText('17 employees get a new pay line from 1 Apr 2027 · 4 promoted')).toBeVisible()
  await expect(page.getByTestId('early')).toContainText('This is 3 months early')
  await expect(page.getByRole('tab', { name: 'India 10' })).toBeVisible()
  await expect(page.getByRole('tab', { name: 'United States 7' })).toBeVisible()
  await app.team('India', 'Engineering')
  // Arjun joined 6 to 12 months before: half of 22% + 6%.
  await expect(app.row('Arjun Das')).toContainText('Half: joined 6–12 months before')
  await expect(app.row('Arjun Das')).toContainText('→ Senior Software Engineer')
  await expect(app.row('Arjun Das')).toContainText('₹8,00,000+14%₹9,12,000')

  await app.openEmployee('Arjun Das')
  await expect(app.history()).toHaveCount(2) // the heading and his joining line
})

test('7 · change the rules after a review: the review follows', async ({ app, page }) => {
  await app.setDefaults()
  await app.openReview()
  await app.team('India', 'Engineering')
  await expect(app.row('Aarav Sharma')).toContainText('+16%')

  await app.openRules()
  await page.getByLabel('Rating 9 raise').fill('18')
  await expect(page.getByTestId('pending')).toContainText('Not applied yet')
  await app.applyRules()

  await app.openReview()
  await app.team('India', 'Engineering')
  await expect(app.row('Aarav Sharma')).toContainText('+18%')
})

test('8 · publish: 17 pay lines, read only, upcoming on the employee until 1 April', async ({ app, page }) => {
  await app.setDefaults()
  await app.openReview()
  await app.button('Publish cycle').click()
  await app.button('No, go back').click()
  await expect(app.button('Publish cycle')).toBeVisible()

  await app.publish('FY 2026–27')
  await expect(app.notice('FY 2026–27 published')).toContainText('17 pay lines added, from 1 Apr 2027')
  await expect(page.getByText('Published · read only')).toBeVisible()
  await expect(page.getByTestId('published-by')).toContainText('Meera Iyer')
  await expect(app.button('Publish cycle')).toHaveCount(0)

  await app.openEmployee('Priya Nair')
  await expect(app.history().nth(1)).toContainText('1 Apr 2027PromotionUpcomingFY 2026–27 cycleAccount Manager')
  await expect(app.history().nth(1)).toContainText('+17.0%')
  await expect(app.history().nth(2)).toContainText('Current')
})

test('9 · mistakes are stopped: a missing rating, extras without a raise, the same rating twice', async ({ app, page }) => {
  await app.openRules()
  await app.typeDefaults()
  await page.getByLabel('Rating 7 raise').fill('')
  await expect(page.getByText('Fill in the default for rating 7')).toBeVisible()
  await expect(app.button('Apply rules')).toBeDisabled()
  await page.getByLabel('Rating 7 raise').fill('6')

  await app.openCountry('India')
  await app.addOverride({ rating: 6, raise: 0, rsus: 100_000 })
  await expect(page.getByTestId('impact')).toHaveText("Rating 6 gets no raise, so it can't get RSUs or variable pay")
  await expect(app.button('+ Add rule override')).toBeDisabled()
  await app.button('Close: Add a rule override').click()

  await app.addOverride({ rating: 9, raise: 18 })
  await app.saveOverride()
  await app.addOverride({ rating: 9, raise: 20 })
  await expect(page.getByTestId('impact')).toContainText('Override 1 already has rating 9')
  await expect(app.button('+ Add rule override')).toBeDisabled()
})

test('10 · two years: the older one is published first, and the next raise builds on it', async ({ app, page }) => {
  await app.reset('none')
  for (const year of ['FY 2025–26', 'FY 2026–27']) {
    await app.planCycle(year)
    await app.setDefaults(year)
  }

  await app.openReview('FY 2026–27')
  await expect(page.getByTestId('problems')).toContainText('Publish FY 2025–26 first: cycles are published oldest first')
  await expect(app.button('Publish cycle')).toBeDisabled()

  for (const year of ['FY 2025–26', 'FY 2026–27']) {
    await app.openReview(year)
    await app.publish(year)
  }
  // Aarav joined on ₹9,00,000. Rated 8, then 9: +11%, then +16% on top.
  await app.openEmployee('Aarav Sharma')
  await expect(app.history().nth(1)).toContainText('₹11,58,840+16.0%')
  await expect(app.history().nth(2)).toContainText('₹9,99,000+11.0%')
  await expect(app.history().nth(3)).toContainText('Joining')
})
