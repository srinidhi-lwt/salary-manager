import type { SalaryLine } from '../../api/employeeDetails'
import { parseDate } from '../../lib/format'
import { isExtra } from './reasons'

export type LineWithChange = SalaryLine & {
  // Percent change from the line before; null for the first line.
  changePct: number | null
}

const percent = (from: number, to: number) => (to / from - 1) * 100

// Lines are oldest first, exactly as recorded.
export function withChanges(lines: SalaryLine[]): LineWithChange[] {
  return lines.map((line, i) => ({
    ...line,
    changePct: i === 0 ? null : percent(lines[i - 1].annual_salary, line.annual_salary),
  }))
}

export type PaySummary = {
  current: LineWithChange
  first: LineWithChange
  growthMultiple: number
  // Annual raises only, each against the line before it, as recorded.
  averageAnnualRaisePct: number | null
  annualRaises: number
  promotions: number
  // When the person started their current job title.
  titleSince: string
  // Cash paid once, so only the last 12 months count. null when none.
  variablePay: { amount: number; paidOn: string } | null
  // RSUs add up: every grant so far. null when none.
  rsus: { amount: number; grants: number } | null
}

function variablePayOf(lines: SalaryLine[], today: Date): PaySummary['variablePay'] {
  const yearAgo = new Date(today.getFullYear() - 1, today.getMonth(), today.getDate())
  const paid = lines.filter((l) => l.variable_pay_amount && parseDate(l.added_on) > yearAgo)
  if (paid.length === 0) return null
  return { amount: paid.reduce((sum, l) => sum + l.variable_pay_amount!, 0), paidOn: paid[paid.length - 1].added_on }
}

function rsusOf(lines: SalaryLine[]): PaySummary['rsus'] {
  const grants = lines.filter((l) => l.rsu_amount)
  if (grants.length === 0) return null
  return { amount: grants.reduce((sum, l) => sum + l.rsu_amount!, 0), grants: grants.length }
}

// lines: up to today, so nothing upcoming is counted.
export function paySummary(lines: SalaryLine[], today: Date = new Date()): PaySummary | null {
  if (lines.length === 0) return null
  // RSUs or variable pay given by hand repeat the pay, so that isn't when
  // the salary was set.
  const changes = withChanges(lines.filter((l) => !isExtra(l.reason)))
  const current = changes[changes.length - 1]
  const first = changes[0]

  const raises = changes.filter((l) => l.reason === 'annual_raise' && l.changePct !== null).map((l) => l.changePct!)

  let since = changes.length - 1
  while (since > 0 && changes[since - 1].job_title === current.job_title) since -= 1

  return {
    current,
    first,
    growthMultiple: current.annual_salary / first.annual_salary,
    averageAnnualRaisePct: raises.length ? raises.reduce((a, b) => a + b, 0) / raises.length : null,
    annualRaises: raises.length,
    promotions: changes.filter((l) => l.reason === 'promotion').length,
    titleSince: changes[since].added_on,
    variablePay: variablePayOf(lines, today),
    rsus: rsusOf(lines),
  }
}

export function formatPercent(value: number): string {
  const sign = value > 0 ? '+' : value < 0 ? '−' : ''
  return `${sign}${Math.abs(value).toFixed(1)}%`
}

// "4 years 8 months", "7 months", "under a month".
export function formatDuration(fromIso: string, to: Date = new Date()): string {
  const from = parseDate(fromIso)
  let months = (to.getFullYear() - from.getFullYear()) * 12 + (to.getMonth() - from.getMonth())
  if (to.getDate() < from.getDate()) months -= 1
  if (months < 1) return 'under a month'
  const years = Math.floor(months / 12)
  const rest = months % 12
  const parts = []
  if (years) parts.push(`${years} ${years === 1 ? 'year' : 'years'}`)
  if (rest) parts.push(`${rest} ${rest === 1 ? 'month' : 'months'}`)
  return parts.join(' ')
}
