import { describe, expect, it } from 'vitest'

import { ben } from '../../test/fixtures'
import { formatDuration, formatPercent, paySummary, withChanges } from './payHistory'

describe('withChanges', () => {
  it('gives each line its change from the line before, as recorded', () => {
    const changes = withChanges(ben.salary_history).map((l) => l.changePct && Number(l.changePct.toFixed(1)))

    expect(changes.slice(0, 5)).toEqual([null, 3.5, 956.8, -90, 4.3])
  })
})

describe('paySummary', () => {
  const summary = paySummary(ben.salary_history)!

  it('compares current pay with pay at joining', () => {
    expect(summary.current.annual_salary).toBe(2_550_000)
    expect(summary.first.annual_salary).toBe(850_000)
    expect(summary.growthMultiple).toBe(3)
  })

  it('averages annual raises as recorded, so an uncorrected typo still counts', () => {
    expect(summary.annualRaises).toBe(10)
    expect(summary.averageAnnualRaisePct!.toFixed(1)).toBe('102.9')
  })

  it('counts promotions and finds when the current title started', () => {
    expect(summary.promotions).toBe(1)
    expect(summary.titleSince).toBe('2022-04-01')
  })

  it('counts variable pay from the last 12 months only, as it is paid once', () => {
    expect(paySummary(ben.salary_history, new Date(2026, 11, 27))!.variablePay).toEqual({ amount: 180_000, paidOn: '2026-04-01' })
    expect(paySummary(ben.salary_history, new Date(2027, 3, 1))!.variablePay).toBeNull()
  })

  it('adds up every RSU grant, however old', () => {
    const lines = ben.salary_history.map((l, i) => (i === 3 ? { ...l, rsu_amount: 50_000 } : l))

    expect(paySummary(lines, new Date(2030, 0, 1))!.rsus).toEqual({ amount: 140_000, grants: 2 })
    expect(paySummary(lines.slice(0, 3))!.rsus).toBeNull()
  })

  it('takes an RSU grant as RSUs only: the salary was set by the line before it', () => {
    const last = ben.salary_history.at(-1)!
    const withGrant = paySummary([...ben.salary_history, { ...last, id: 99, reason: 'rsu_grant', added_on: '2026-12-01', rsu_amount: 10_000 }])!

    expect(withGrant.current.added_on).toBe('2026-04-01')
    expect(withGrant.rsus).toEqual({ amount: 100_000, grants: 2 })
  })

  it('has nothing to say without any lines', () => {
    expect(paySummary([])).toBeNull()
  })
})

describe('formatting', () => {
  it('writes percentages with a sign', () => {
    expect(formatPercent(10.87)).toBe('+10.9%')
    expect(formatPercent(-90)).toBe('−90.0%')
  })

  it('writes durations in years and months', () => {
    const today = new Date(2026, 11, 18)
    expect(formatDuration('2022-04-01', today)).toBe('4 years 8 months')
    expect(formatDuration('2026-05-20', today)).toBe('6 months')
    expect(formatDuration('2026-12-10', today)).toBe('under a month')
  })
})
