import type { SalaryReason } from '../../api/employeeDetails'

// How each kind of pay change looks, in the chart and the table alike.
// Shape as well as colour, so the reason never depends on colour alone.
export const REASONS: Record<SalaryReason, { label: string; color: string; shape: string }> = {
  joining: { label: 'Joining', color: '#9c36b5', shape: 'M3 8a5 5 0 1 0 10 0a5 5 0 1 0-10 0' },
  annual_raise: { label: 'Annual raise', color: '#9c36b5', shape: 'M3 8a5 5 0 1 0 10 0a5 5 0 1 0-10 0' },
  promotion: { label: 'Promotion', color: '#257de0', shape: 'M8 1L15 14H1Z' },
  correction: { label: 'Correction', color: '#00b894', shape: 'M2 2H14V14H2Z' },
  rsu_grant: { label: 'RSU grant', color: '#e8590c', shape: 'M8 1L15 8L8 15L1 8Z' },
  variable_pay: { label: 'Variable pay', color: '#c2255c', shape: 'M6 1H10V6H15V10H10V15H6V10H1V6H6Z' },
}

// RSUs and variable pay given by hand: the salary and title stay as they were.
export const isExtra = (reason: SalaryReason): reason is 'rsu_grant' | 'variable_pay' => reason === 'rsu_grant' || reason === 'variable_pay'
