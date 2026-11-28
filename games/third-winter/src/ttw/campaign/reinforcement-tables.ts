import type { Side } from '@ocs-eastern/series/state-types'

/** TTW SR §1.7a–b; Axis/Soviet Player Booklet p.2, visually checked against the original cards. */
export interface TtwTableReplacements {
  pax: number
  eq: readonly number[]
  air: number
  ally: number
  special: boolean
}

export type TtwTableSpecialReplacement = 'hedgehog' | 'artillery' | 'aa' | 'hq' | 'pontoon' | 'assault'
  | 'flak' | 'tiger' | 'alert'

const validTotal = (total: number) => Number.isInteger(total) && total >= 2 && total <= 12

/** TTW Axis Player Booklet p.2: city losses are cumulative; end rows absorb modified totals outside 2–12. */
export function ttwSupplyTable(side: Side, total: number, year: number, occupiedAxisCities = 0):
  { citiesSp: number; headquartersSp: number } | { sovietSp: number } | undefined {
  if (!validTotal(total) || (year !== 1943 && year !== 1944) ||
    !Number.isInteger(occupiedAxisCities) || occupiedAxisCities < 0 || occupiedAxisCities > 3) return undefined
  if (side === 'axis') {
    const roll = Math.max(2, total - occupiedAxisCities)
    return { citiesSp: 5, headquartersSp: roll <= 3 ? 8 : roll <= 5 ? 9 : roll <= 8 ? 10 : roll <= 10 ? 11 : 12 }
  }
  // TTW Soviet Player Booklet p.2: +1 applies to the Supply Table in 1944, not the Replacements Table.
  const roll = Math.min(12, total + (year === 1944 ? 1 : 0))
  return { sovietSp: roll <= 3 ? 14 : roll <= 5 ? 16 : roll <= 7 ? 18 : roll <= 10 ? 20 : 22 }
}

/** TTW SR §1.7a; both Player Booklets p.2. Eq entries retain their individual maximum AR. */
export function ttwReplacementTable(side: Side, total: number): TtwTableReplacements | undefined {
  if (!validTotal(total)) return undefined
  if (side === 'axis') {
    if (total <= 4) return { pax: 0, eq: [], air: 0, ally: 0, special: false }
    return { pax: total >= 10 ? 2 : 1, eq: [total <= 7 ? 4 : 5], air: 1,
      ally: total >= 10 ? 1 : 0, special: true }
  }
  if (total <= 3) return { pax: 1, eq: [], air: 1, ally: 0, special: false }
  if (total <= 5) return { pax: 1, eq: [2], air: 1, ally: 0, special: false }
  if (total <= 7) return { pax: 1, eq: [2, 3], air: 1, ally: 0, special: false }
  return { pax: total <= 10 ? 2 : 3, eq: total <= 10 ? [3, 3, 4] : [4, 4, 5], air: 2, ally: 0, special: true }
}

/** TTW SR §1.7b; both Player Booklets p.2. Each result opens the existing separate SR roll window. */
export function ttwSpecialReplacementTable(side: Side, face: number): readonly TtwTableSpecialReplacement[] | undefined {
  if (!Number.isInteger(face) || face < 1 || face > 6) return undefined
  if (side === 'axis') return face === 1 ? ['artillery', 'tiger'] : face === 2 ? ['flak', 'tiger']
    : face === 3 ? ['hq'] : ['hedgehog', 'alert']
  return [[ 'hedgehog' ], [ 'artillery' ], [ 'aa' ], [ 'hq' ], [ 'pontoon' ], [ 'assault' ]][face - 1] as TtwTableSpecialReplacement[]
}
