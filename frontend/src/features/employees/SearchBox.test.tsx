import { act, fireEvent, screen } from '@testing-library/react'
import { beforeEach, describe, expect, it, vi } from 'vitest'

import { renderWithProviders } from '../../test/render'
import { SearchBox } from './SearchBox'

// The test moves the time itself, so a slow computer can't change the result.
beforeEach(() => {
  vi.useFakeTimers()
})
const wait = (ms: number) => act(() => vi.advanceTimersByTime(ms))

describe('SearchBox', () => {
  it('searches once, after typing pauses', () => {
    const onSearch = vi.fn()
    renderWithProviders(<SearchBox value="" onSearch={onSearch} />)

    for (const typed of ['r', 'ra', 'rao']) {
      fireEvent.change(screen.getByRole('searchbox', { name: 'Search employees' }), { target: { value: typed } })
      wait(299)
    }
    expect(onSearch).not.toHaveBeenCalled()

    wait(1)
    expect(onSearch.mock.calls).toEqual([['rao']])
  })

  it('shows outside changes, such as Clear filters, without searching again', () => {
    const onSearch = vi.fn()
    const { rerender } = renderWithProviders(<SearchBox value="rao" onSearch={onSearch} />)

    rerender(<SearchBox value="" onSearch={onSearch} />)

    expect(screen.getByRole('searchbox')).toHaveValue('')
    wait(1_000)
    expect(onSearch).not.toHaveBeenCalled()
  })
})
