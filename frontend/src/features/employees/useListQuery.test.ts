import { act, renderHook } from '@testing-library/react'
import { describe, expect, it } from 'vitest'

import { useListQuery } from './useListQuery'

describe('useListQuery', () => {
  it('follows the back button', () => {
    const { result } = renderHook(() => useListQuery())
    act(() => result.current[1]({ status: 'all' }))

    act(() => {
      window.history.replaceState(null, '', '/')
      window.dispatchEvent(new PopStateEvent('popstate'))
    })

    expect(result.current[0].status).toBe('active')
  })
})
