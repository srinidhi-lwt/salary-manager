import { useSyncExternalStore } from 'react'

// A few screens don't need a routing library: the page address is the
// single source of truth, as it already is for the list's filters.

export type Route =
  | { name: 'list' }
  | { name: 'employee'; id: number }
  | { name: 'raise_rules' }
  | { name: 'cycles' }
  | { name: 'overview' }
  | { name: 'pay_changes' }
  | { name: 'cycle'; id: number }
  // A cycle's review page: before publishing, and its pay changes after.
  | { name: 'cycle_review'; id: number }
  | { name: 'not_found' }

export function matchRoute(pathname: string): Route {
  if (pathname === '/' || pathname === '') return { name: 'list' }
  const employee = /^\/employees\/(\d+)\/?$/.exec(pathname)
  if (employee) return { name: 'employee', id: Number(employee[1]) }
  if (/^\/appraisal-rules\/?$/.test(pathname)) return { name: 'raise_rules' }
  if (/^\/cycles\/?$/.test(pathname)) return { name: 'cycles' }
  if (/^\/overview\/?$/.test(pathname)) return { name: 'overview' }
  if (/^\/pay-changes\/?$/.test(pathname)) return { name: 'pay_changes' }
  const cycle = /^\/cycles\/(\d+)\/?$/.exec(pathname)
  if (cycle) return { name: 'cycle', id: Number(cycle[1]) }
  const review = /^\/cycles\/(\d+)\/review\/?$/.exec(pathname)
  if (review) return { name: 'cycle_review', id: Number(review[1]) }
  return { name: 'not_found' }
}

const NAVIGATED = 'app:navigated'

// Moves to another screen without reloading; the back button returns.
export function navigate(to: string, state: unknown = null) {
  window.history.pushState(state, '', to)
  window.scrollTo(0, 0)
  window.dispatchEvent(new Event(NAVIGATED))
}

function subscribe(onChange: () => void) {
  window.addEventListener('popstate', onChange)
  window.addEventListener(NAVIGATED, onChange)
  return () => {
    window.removeEventListener('popstate', onChange)
    window.removeEventListener(NAVIGATED, onChange)
  }
}

export function useRoute(): Route {
  const pathname = useSyncExternalStore(subscribe, () => window.location.pathname)
  return matchRoute(pathname)
}
