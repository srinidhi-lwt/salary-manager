import '@testing-library/jest-dom/vitest'

import { notifications } from '@mantine/notifications'
import { cleanup } from '@testing-library/react'
import { afterEach, beforeEach, vi } from 'vitest'

// Every test runs at the same moment, whatever the day: 23 Dec 2026, 10:00.
// Only the date is fixed; timers still run.
beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 11, 23, 10) })
})

// Leave nothing for the next test: the page, its address, the stand-in server,
// the clock, and messages like "Pay change recorded", which live in one shared list.
afterEach(() => {
  cleanup()
  notifications.clean()
  vi.useRealTimers()
  vi.unstubAllGlobals()
  window.history.replaceState(null, '', '/')
})

// jsdom lacks these browser APIs, which Mantine's components use.
Object.defineProperty(window, 'matchMedia', {
  writable: true,
  value: (query: string) => ({
    matches: false,
    media: query,
    onchange: null,
    addEventListener: () => {},
    removeEventListener: () => {},
    addListener: () => {},
    removeListener: () => {},
    dispatchEvent: () => false,
  }),
})

class ResizeObserverStub {
  observe() {}
  unobserve() {}
  disconnect() {}
}
window.ResizeObserver = ResizeObserverStub

// jsdom doesn't scroll; screens call this when they change.
window.scrollTo = () => {}

// Mantine's dropdowns scroll the chosen option into view.
Element.prototype.scrollIntoView = () => {}
