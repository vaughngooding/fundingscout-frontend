import { describe, it, expect } from 'vitest'
import {
  FUNDING_TYPES,
  LATE_STAGE_FUNDING_TYPES,
  ANY_FUNDING_TYPE,
  isAnyFundingType,
  toggleFundingTypeSelection,
} from '../funding-types'
import { formatFundingType, fundingTypeBadgeColor } from '../utils'

describe('FUNDING_TYPES', () => {
  it('includes the late-stage types that were missing before 2026-12-14', () => {
    for (const t of LATE_STAGE_FUNDING_TYPES) expect(FUNDING_TYPES).toContain(t)
    expect(FUNDING_TYPES).toContain('series-e')
    expect(FUNDING_TYPES).toContain('series-f')
    expect(FUNDING_TYPES).toContain('growth')
  })

  it('keeps the original six so stored preferences still resolve', () => {
    for (const t of ['pre-seed', 'seed', 'series-a', 'series-b', 'series-c', 'series-d']) {
      expect(FUNDING_TYPES).toContain(t)
    }
  })

  it('never contains the "any" sentinel (it is not a stored value)', () => {
    expect(FUNDING_TYPES as readonly string[]).not.toContain(ANY_FUNDING_TYPE)
  })

  it('has a display label and a badge color for every type', () => {
    const fallback = fundingTypeBadgeColor('definitely-not-a-type')
    for (const t of FUNDING_TYPES) {
      expect(formatFundingType(t)).toMatch(/^[A-Z]/)
      expect(fundingTypeBadgeColor(t)).not.toBe(fallback)
    }
  })
})

describe('isAnyFundingType', () => {
  it('treats empty, null and undefined as "any"', () => {
    expect(isAnyFundingType([])).toBe(true)
    expect(isAnyFundingType(null)).toBe(true)
    expect(isAnyFundingType(undefined)).toBe(true)
  })
  it('is false once a type is selected', () => {
    expect(isAnyFundingType(['seed'])).toBe(false)
  })
})

describe('toggleFundingTypeSelection', () => {
  it('adds a type that is not selected', () => {
    expect(toggleFundingTypeSelection(['seed'], 'series-a')).toEqual(['seed', 'series-a'])
  })
  it('removes a type that is selected', () => {
    expect(toggleFundingTypeSelection(['seed', 'series-a'], 'seed')).toEqual(['series-a'])
  })
  it('selecting "any" clears the selection', () => {
    expect(toggleFundingTypeSelection(['seed', 'growth'], ANY_FUNDING_TYPE)).toEqual([])
  })
  it('selecting a type after "any" leaves the any state', () => {
    const afterAny = toggleFundingTypeSelection(['seed'], ANY_FUNDING_TYPE)
    const next = toggleFundingTypeSelection(afterAny, 'growth')
    expect(next).toEqual(['growth'])
    expect(isAnyFundingType(next)).toBe(false)
  })
  it('does not mutate its input', () => {
    const input = ['seed']
    toggleFundingTypeSelection(input, 'series-a')
    expect(input).toEqual(['seed'])
  })
})
