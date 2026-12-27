import { screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it, vi } from 'vitest'

import type { EmployeeDetails } from '../../api/employeeDetails'
import { ben } from '../../test/fixtures'
import { renderWithProviders } from '../../test/render'
import { EmployeePage } from './EmployeePage'

// Ben: Operations Head on ₹25,50,000 since 1 Apr 2026 (no higher title).
function fakeApi(details: EmployeeDetails = ben, reply = { status: 201, body: { employee: { ...ben.employee, annual_salary: 2_932_500 } } as unknown }) {
  const fetchMock = vi.fn(async (_url: string, init?: RequestInit) =>
    init?.method === 'POST' ? Response.json(reply.body, { status: reply.status }) : Response.json(details),
  )
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

const posted = (fetchMock: ReturnType<typeof fakeApi>) => fetchMock.mock.calls.filter(([, init]) => init?.method === 'POST')

async function openForm() {
  renderWithProviders(<EmployeePage id={5936} />)
  await userEvent.click(await screen.findByRole('button', { name: 'Record pay change' }))
  return screen.getByRole('dialog', { name: /^Record Ben Harris's pay change/ })
}

const salaryBox = (form: HTMLElement) => within(form).getByRole('textbox', { name: 'New yearly salary (INR)' })

describe('Record pay change', () => {
  it('fills the amount from a quick pick and records it, then confirms', async () => {
    const fetchMock = fakeApi()
    const form = await openForm()
    expect(within(form).getByTestId('current-pay')).toHaveTextContent('₹25,50,000')
    expect(within(form).getAllByLabelText('Applies from')[0]).toHaveValue('December 2026')
    expect(within(form).getAllByRole('radio')).toHaveLength(5)

    await userEvent.click(within(form).getByRole('button', { name: '+15%' }))
    expect(within(form).getByTestId('pay-change-line')).toHaveTextContent('₹25,50,000 → ₹29,32,500 · +15.0%')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))

    const [post] = posted(fetchMock)
    expect(post[0]).toBe('/api/employees/5936/salary_changes')
    expect(JSON.parse(String(post[1]!.body))).toEqual({
      reason: 'annual_raise', added_on: '2026-12-01', annual_salary: 2_932_500, job_title_id: 3, note: '',
    })
    const notice = await screen.findByRole('alert')
    expect(notice).toHaveTextContent('Pay change recorded')
    expect(notice).toHaveTextContent('Ben Harris: ₹25,50,000 → ₹29,32,500 (+15.0%), from 1 Dec 2026.')
    await waitFor(() => expect(screen.queryByRole('dialog')).not.toBeInTheDocument())
  })

  it('adds RSUs and shows what the employee will hold; the salary stays', async () => {
    const fetchMock = fakeApi({ ...ben, pay_change: { ...ben.pay_change!, rsus_held: 90_000 } })
    const form = await openForm()
    await userEvent.click(within(form).getByRole('radio', { name: /RSUs/ }))
    expect(within(form).getByTestId('current-pay')).toHaveTextContent('₹90,000')
    await userEvent.click(within(form).getAllByLabelText('Applies from')[0])
    expect(screen.getAllByRole('option').map((o) => o.textContent)).toEqual(['December 2026', 'November 2026', 'October 2026'])

    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))
    expect(within(form).getByText('Enter the RSUs to add')).toBeInTheDocument()
    expect(posted(fetchMock)).toHaveLength(0)

    await userEvent.type(within(form).getByRole('textbox', { name: 'RSUs to add, by value (INR)' }), '50000')
    expect(within(form).getByTestId('pay-change-line')).toHaveTextContent('RSUs held: ₹90,000 → ₹1,40,000')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))

    expect(JSON.parse(String(posted(fetchMock)[0][1]!.body))).toEqual({ reason: 'rsu_grant', added_on: '2026-12-01', rsu_amount: 50_000, note: '' })
    expect(await screen.findByRole('alert')).toHaveTextContent('RSUs addedBen Harris: +₹50,000 RSUs, ₹1,40,000 held, from 1 Dec 2026.')
  })

  it('offers a contractor only a raise or a correction', async () => {
    fakeApi({
      ...ben,
      employee: { ...ben.employee, employment_type: 'contractor' },
      pay_change: { ...ben.pay_change!, reasons: ['annual_raise', 'correction'] },
    })
    const form = await openForm()
    expect(within(form).getAllByRole('radio').map((r) => r.textContent)).toEqual([expect.stringMatching(/^Annual raise/), expect.stringMatching(/^Correction/)])
  })

  it('adds variable pay, shows what the last 12 months come to; the salary stays', async () => {
    const fetchMock = fakeApi()
    const form = await openForm()
    await userEvent.click(within(form).getByRole('radio', { name: /Variable pay/ }))
    expect(within(form).getByTestId('current-pay')).toHaveTextContent('₹1,80,000')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))
    expect(within(form).getByText('Enter the variable pay to add')).toBeInTheDocument()

    await userEvent.type(within(form).getByRole('textbox', { name: 'Variable pay to add (INR)' }), '50000')
    expect(within(form).getByTestId('pay-change-line')).toHaveTextContent('Variable pay, last 12 months: ₹1,80,000 → ₹2,30,000')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))

    expect(posted(fetchMock)).toHaveLength(1)
    expect(JSON.parse(String(posted(fetchMock)[0][1]!.body))).toEqual({ reason: 'variable_pay', added_on: '2026-12-01', variable_pay_amount: 50_000, note: '' })
    expect(await screen.findByRole('alert')).toHaveTextContent('Variable pay addedBen Harris: +₹50,000 variable pay, ₹2,30,000 in the last 12 months, from 1 Dec 2026.')
  })

  it('turns the box red past +30%, and sends nothing', async () => {
    const fetchMock = fakeApi()
    const form = await openForm()

    await userEvent.type(salaryBox(form), '3400000')
    expect(within(form).getByText('At most 30% more: up to ₹33,15,000')).toBeInTheDocument()
    expect(salaryBox(form)).toHaveAttribute('aria-invalid', 'true')

    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))
    expect(posted(fetchMock)).toHaveLength(0)
  })

  it('offers only what recent raises have left, month by month', async () => {
    const highest_by_month = { ...ben.pay_change!.highest_by_month, '2026-12-01': 2_805_000 }
    fakeApi({ ...ben, pay_change: { ...ben.pay_change!, highest_by_month } })
    const form = await openForm()

    expect(within(form).getByText('Up to ₹28,05,000: raises in the last 12 months can add up to 30%')).toBeInTheDocument()
    expect(within(form).getByRole('button', { name: '+15%' })).toBeDisabled()

    await userEvent.click(within(form).getAllByLabelText('Applies from')[0])
    await userEvent.click(screen.getByRole('option', { name: 'January 2027 · upcoming' }))
    expect(within(form).getByText('Up to ₹33,15,000 (+30%)')).toBeInTheDocument()
    expect(within(form).getByRole('button', { name: '+15%' })).toBeEnabled()
  })

  it('lets a correction bring pay down within 30%, exact to the cent, with a note', async () => {
    const fetchMock = fakeApi()
    const form = await openForm()

    await userEvent.click(within(form).getByRole('radio', { name: /Correction/ }))
    expect(within(form).queryByRole('button', { name: '+15%' })).not.toBeInTheDocument()
    expect(within(form).getByText('Allowed: ₹17,85,000 to ₹33,15,000')).toBeInTheDocument()

    await userEvent.type(salaryBox(form), '1700000')
    expect(within(form).getByText('Must be within 30% of the current pay: ₹17,85,000 to ₹33,15,000')).toBeInTheDocument()

    await userEvent.clear(salaryBox(form))
    await userEvent.type(salaryBox(form), '2450000.75')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))
    expect(await within(form).findByText(/A note is needed for a correction/)).toBeInTheDocument()
    expect(posted(fetchMock)).toHaveLength(0)

    await userEvent.type(within(form).getByRole('textbox', { name: /Note/ }), 'Typed 25,50,000 instead of 24,50,000')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))
    await waitFor(() => expect(posted(fetchMock)).toHaveLength(1))
    expect(JSON.parse(String(posted(fetchMock)[0][1]!.body))).toMatchObject({ reason: 'correction', annual_salary: 2_450_000.75 })
  })

  it('can fix only the job title, keeping pay with cents exactly as it is', async () => {
    const pay = 1_092_512.55
    const fetchMock = fakeApi({ ...ben, pay_change: { ...ben.pay_change!, base: { ...ben.pay_change!.base, annual_salary: pay } } })
    const form = await openForm()

    await userEvent.click(within(form).getByRole('radio', { name: /Correction/ }))
    await userEvent.click(within(form).getByRole('button', { name: 'Keep ₹10,92,512.55' }))
    expect(within(form).getByText('A correction must change the pay or the title')).toBeInTheDocument()
    await userEvent.click(within(form).getAllByLabelText('Job title')[0])
    await userEvent.click(screen.getByRole('option', { name: 'Operations Manager' }))
    await userEvent.type(within(form).getByRole('textbox', { name: /Note/ }), 'Wrong title')
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))

    await waitFor(() => expect(posted(fetchMock)).toHaveLength(1))
    expect(JSON.parse(String(posted(fetchMock)[0][1]!.body))).toMatchObject({ annual_salary: pay, job_title_id: 2 })
  })

  it('offers a promotion only to a higher title in the same department', async () => {
    fakeApi({
      ...ben,
      employee: { ...ben.employee, job_title: 'Operations Manager' },
      pay_change: { ...ben.pay_change!, current_job_title_id: 2, promotion_titles: [{ id: 3, title: 'Operations Head' }] },
    })
    const form = await openForm()

    await userEvent.click(within(form).getByRole('radio', { name: /Promotion/ }))

    expect(within(form).getAllByLabelText('Job title')[0]).toHaveValue('Operations Head')
  })

  it("says so when there is no higher title, and won't save", async () => {
    fakeApi()
    const form = await openForm()

    await userEvent.click(within(form).getByRole('radio', { name: /Promotion/ }))

    expect(within(form).getByText('There is no higher title in Operations')).toBeInTheDocument()
    expect(within(form).getByRole('button', { name: 'Save changes' })).toBeDisabled()
  })

  it('offers 2 months back to 3 ahead, marks months ahead as upcoming, and says so once saved', async () => {
    const fetchMock = fakeApi()
    const form = await openForm()

    await userEvent.click(within(form).getAllByLabelText('Applies from')[0])
    expect(screen.getAllByRole('option').map((o) => o.textContent)).toEqual([
      'March 2027 · upcoming', 'February 2027 · upcoming', 'January 2027 · upcoming',
      'December 2026', 'November 2026', 'October 2026',
    ])
    await userEvent.click(screen.getByRole('option', { name: 'March 2027 · upcoming' }))
    expect(within(form).getByText("Upcoming: today's pay stays as it is until 1 Mar 2027")).toBeInTheDocument()

    await userEvent.click(within(form).getByRole('button', { name: '+15%' }))
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))

    expect(JSON.parse(String(posted(fetchMock)[0][1]!.body))).toMatchObject({ added_on: '2027-03-01' })
    expect(await screen.findByRole('alert')).toHaveTextContent(
      "from 1 Mar 2027. Upcoming: today's pay stays as it is until then.",
    )
  })

  it('while a change is upcoming, offers only a correction to it, from its month', async () => {
    fakeApi({
      ...ben,
      pay_change: {
        ...ben.pay_change!,
        reasons: ['correction'],
        months: ['2027-03-01'],
        base: { annual_salary: 2_932_500, added_on: '2027-03-01', job_title: 'Operations Head', upcoming: true },
      },
    })
    const form = await openForm()

    expect(within(form).getByText('A change from 1 Mar 2027 is coming up')).toBeInTheDocument()
    expect(within(form).getAllByRole('radio').map((r) => r.textContent)).toEqual([expect.stringMatching(/^Correction/)])
    expect(within(form).getByText('Upcoming yearly salary')).toBeInTheDocument()
    expect(within(form).getByTestId('current-pay')).toHaveTextContent('₹29,32,500')
    expect(within(form).getAllByLabelText('Applies from')[0]).toHaveValue('March 2027 · upcoming')
  })

  it("shows the server's answer under the field it is about", async () => {
    fakeApi(ben, {
      status: 422,
      body: { errors: ['Added on must be the 1st of a month'], field_errors: { added_on: ['Added on must be the 1st of a month'] } },
    })
    const form = await openForm()

    await userEvent.click(within(form).getByRole('button', { name: '+20%' }))
    await userEvent.click(within(form).getByRole('button', { name: 'Save changes' }))

    expect(await within(form).findByText('Added on must be the 1st of a month')).toBeInTheDocument()
  })
})
