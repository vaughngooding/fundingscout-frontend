/**
 * Funding-round types a user can filter on.
 *
 * These strings must match what the ingestion pipeline writes to
 * `funding_rounds.funding_type` — `match_funding_to_users()` does a plain
 * `NEW.funding_type = ANY(user_preferences.funding_types)`, and the Explore
 * page runs `.in('funding_type', …)`. There is no mapping layer.
 *
 * "Any" is NOT a stored value. An empty `funding_types` array means "match
 * every round type" everywhere (DB matcher, Explore query, dashboard filter),
 * so the Any control simply clears the selection.
 *
 * Deliberately not selectable (noise for a seller, but still reachable via
 * Any): debt, grant, convertible-note, bridge, extension, unknown.
 *
 * History: until 2026-12-14 this list stopped at series-d, and onboarding
 * forced users to pick at least one type. Anyone who "selected everything"
 * was silently excluded from series-e / series-f / growth rounds — ~45% of
 * the ≥$50M flow. Migration 20261214_funding_types_late_stage backfilled
 * existing selections.
 */
export const FUNDING_TYPES = [
  'pre-seed',
  'seed',
  'series-a',
  'series-b',
  'series-c',
  'series-d',
  'series-e',
  'series-f',
  'growth',
] as const

export type FundingType = (typeof FUNDING_TYPES)[number]

/** Types added on 2026-12-14. Exported so the backfill and tests agree. */
export const LATE_STAGE_FUNDING_TYPES: readonly FundingType[] = ['series-e', 'series-f', 'growth']

/**
 * Sentinel the UI uses for the "Any" control. Never written to the database:
 * selecting it clears the array, and an empty array is what "any" means.
 */
export const ANY_FUNDING_TYPE = 'any'

/** True when the selection matches every round type (empty / missing array). */
export function isAnyFundingType(selection: readonly string[] | null | undefined): boolean {
  return !selection || selection.length === 0
}

/**
 * Pure toggle for a multi-select of round types. Selecting "Any" clears the
 * selection; selecting a concrete type adds or removes it (which implicitly
 * leaves "Any" state, since the array is no longer empty).
 */
export function toggleFundingTypeSelection(
  current: readonly string[],
  type: string,
): string[] {
  if (type === ANY_FUNDING_TYPE) return []
  return current.includes(type) ? current.filter((t) => t !== type) : [...current, type]
}
