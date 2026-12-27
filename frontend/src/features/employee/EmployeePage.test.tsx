import { screen, within } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'

import { ben } from '../../test/fixtures'
import { renderWithProviders } from '../../test/render'
import { EmployeePage } from './EmployeePage'

function fakeApi(status: number, body: unknown) {
  vi.stubGlobal('fetch', vi.fn(async () => Response.json(body, { status })))
}

describe('EmployeePage', () => {
  it('shows who the person is and their current job', async () => {
    fakeApi(200, ben)
    renderWithProviders(<EmployeePage id={5936} />)

    expect(await screen.findByRole('heading', { name: 'Ben Harris' })).toBeInTheDocument()
    expect(screen.getByText('ACM-05936')).toBeInTheDocument()
    expect(screen.getByText('Active')).toBeInTheDocument()
    expect(screen.getAllByText('Job title')[0].nextElementSibling).toHaveTextContent('Operations Head')
    expect(screen.getByText('India (INR)')).toBeInTheDocument()
  })

  it('shows variable pay and RSUs held at the top, apart from the salary', async () => {
    fakeApi(200, ben)
    renderWithProviders(<EmployeePage id={5936} />)

    const card = async (label: string) => (await screen.findByText(label)).parentElement!
    expect(await card('Variable pay, last 12 months')).toHaveTextContent('₹1,80,000Last given 1 Apr 2026 · not in the salary')
    expect(await card('RSUs held')).toHaveTextContent('₹90,000From 1 grant · not in the salary')
  })

  it('shows the pay summary and every history line, newest first', async () => {
    fakeApi(200, ben)
    renderWithProviders(<EmployeePage id={5936} />)

    expect(await screen.findByText('Current yearly salary')).toBeInTheDocument()
    expect(screen.getByText('3.0×')).toBeInTheDocument()
    const rows = within(screen.getByRole('table', { name: 'Pay history' })).getAllByRole('row').slice(1)
    expect(rows).toHaveLength(14)
    expect(rows[0]).toHaveTextContent('1 Apr 2026')
    // Who recorded it, variable pay and RSUs in their own columns; only the latest is current.
    expect(rows[0]).toHaveTextContent('Current')
    expect(rows[0]).toHaveTextContent('Sara Lim')
    expect(rows[0]).toHaveTextContent('₹1,80,000')
    expect(rows[0]).toHaveTextContent('₹90,000')
    expect(rows[1]).toHaveTextContent('Daniel Brooks')
    expect(rows[1]).not.toHaveTextContent('Current')
    expect(rows[13]).toHaveTextContent('Joining')
    expect(rows[13]).toHaveTextContent('₹1,00,000')
  })

  it('shows an upcoming line only in the pay history, with when it starts and when it was recorded', async () => {
    const upcoming = {
      ...ben.salary_history[13], id: 15, added_on: '2027-03-01', is_current: false, upcoming: true,
      recorded_on: '2026-12-18', annual_salary: 2_932_500, recorded_by: 'Meera Iyer', variable_pay_amount: null, rsu_amount: null,
    }
    fakeApi(200, { ...ben, salary_history: [...ben.salary_history, upcoming] })
    renderWithProviders(<EmployeePage id={5936} />)

    const rows = within(await screen.findByRole('table', { name: 'Pay history' })).getAllByRole('row').slice(1)
    expect(rows[0]).toHaveTextContent('1 Mar 2027')
    expect(rows[0]).toHaveTextContent('Upcoming')
    expect(rows[0]).toHaveTextContent('Meera Iyeron 18 Dec 2026')
    expect(rows[1]).toHaveTextContent('Current')
    expect(rows[1]).toHaveTextContent('on 1 Apr 2026')
    // Today's pay and the chart stop at today: 14 points, not 15.
    expect(screen.getAllByText('₹25,50,000').length).toBeGreaterThan(0)
    expect(screen.getAllByRole('button', { name: /^\d+ \w+ \d{4}, / })).toHaveLength(14)
  })

  it('returns to the list with the filters it came from', async () => {
    fakeApi(200, ben)
    window.history.replaceState({ listSearch: '?country=IN' }, '', '/employees/5936')
    renderWithProviders(<EmployeePage id={5936} />)

    expect(screen.getByRole('link', { name: '← Employees & salaries' })).toHaveAttribute('href', '/?country=IN')
  })

  it('says so when there is no such employee', async () => {
    fakeApi(404, { error: 'No employee with id 999' })
    renderWithProviders(<EmployeePage id={999} />)

    expect(await screen.findByText('No such employee')).toBeInTheDocument()
  })

  it("shows the person's rating in each appraisal cycle, and marks raises from a cycle", async () => {
    fakeApi(200, ben)
    renderWithProviders(<EmployeePage id={5936} />)

    const ratings = await screen.findByRole('table', { name: 'Ratings' })
    const rows = within(ratings).getAllByRole('row').slice(1).map((row: HTMLElement) => row.textContent)
    expect(rows).toEqual([
      'FY 2026–279/10 · Beyond expectations—23 Dec 2026',
      'FY 2025–268/10 · Met all expectations—15 Mar 2026',
      'FY 2021–229/10 · Beyond expectationsPromoted15 Mar 2022',
    ])
    expect(screen.getAllByText('FY 2025–26 cycle').length).toBeGreaterThan(0)
  })
})
