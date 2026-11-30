import { SERIES_CONSTANTS } from './constants.ts'

// OCS v4.3 §4.8a 地面堆叠上限（契约键 stacking.combatReLimit）。
// 作品/剧本不得另写字面量；需要覆盖时在专规层加覆盖点，不改本值。
export const COMBAT_RE_LIMIT = SERIES_CONSTANTS['stacking.combatReLimit'].value

/** §4.8a：该格合计 RE 是否超过上限。 */
export function overstacked(totalRe: number): boolean {
  return totalRe > COMBAT_RE_LIMIT
}
