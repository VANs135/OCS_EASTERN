import type { Phase } from '../turn.ts'
import { blankVerdict } from './blanks.ts'
import type { NavalVerdict } from './types.ts'

/** OCS v4.3 18.5 两栖登陆（ALT）。 */

/**
 * OCS 18.5 章首、OCS 18.5a–e：登陆艇在沿海格结束移动、卸载战斗单位；
 * 仅限于没有防守者的沿海格（有守军走滩头突击 OCS 18.6）；
 * 需要 ALT 的登陆只在移动阶段；SP／运输点数不能通过 ALT 登陆。
 */
export function canAmphibiousLand(input: {
  phase: Phase
  coastalHex: boolean
  defended: boolean
  cargoKind: 'unit' | 'sp' | 'transportPoint'
  craftEndedMovement: boolean
  postLandingMode?: 'combat' | 'move' | 'reserve' | 'strat' | 'dg'
}): NavalVerdict {
  if (input.phase !== 'movement') return { ok: false, rule: '18.5d', reason: '需要 ALT 的登陆只在移动阶段' }
  if (!input.coastalHex) return { ok: false, rule: '18.5', reason: '只能在沿海格登陆' }
  if (input.defended) return { ok: false, rule: '18.5', reason: '有防守者的沿海格按滩头突击 18.6 结算' }
  if (input.cargoKind !== 'unit') return { ok: false, rule: '18.5e', reason: 'SP 和运输点数不能通过 ALT 登陆' }
  if (!input.craftEndedMovement) return { ok: false, rule: '18.5a', reason: '登陆艇必须在此结束移动' }
  if (input.postLandingMode !== 'combat' && input.postLandingMode !== 'move') {
    return { ok: false, rule: '18.5c', reason: '卸载后的战斗单位必须处于战斗或移动模式' }
  }
  return { ok: true, rule: '18.5' }
}

/** OCS 18.5g：使用友方港口容量的登陆无需 ALT。 */
export function landingRequiresAlt(input: { viaFriendlyPortCapacity: boolean }): boolean {
  return !input.viaFriendlyPortCapacity
}

/** OCS 18.5d：需要 ALT 的登陆只在移动阶段；免 ALT 的港口登陆也可在反应／进击阶段。 */
export function altRequiresMovementPhase(input: { viaFriendlyPortCapacity: boolean; phase: Phase }): NavalVerdict {
  if (input.phase === 'movement') return { ok: true, rule: '18.5d' }
  if (input.viaFriendlyPortCapacity && (input.phase === 'reaction' || input.phase === 'exploitation')) {
    return { ok: true, rule: '18.5d' }
  }
  return { ok: false, rule: '18.5d', reason: '需要 ALT 的登陆只能在移动阶段' }
}

/** OCS 18.5f：一个格内有单位登陆时，为该格每组掷 2 枚骰子（按登陆格 × 组数计）。 */
export function altDiceCount(input: { landingHexes: number; groupsPerHex: number }): number {
  return input.landingHexes * input.groupsPerHex
}

/**
 * OCS 18.5f-A：格内有多种地形时，使用让 ALT 掷骰最难的地形。
 * 原文未给「最难」排序，必须由调用方注入比较器，否则登记留白。
 */
export function altTerrain(
  terrains: readonly string[],
  rank?: (terrains: readonly string[]) => string,
): { ok: true; terrain: string } | { ok: false; rule: string; reason: string; blank: string } {
  if (terrains.length === 0) return { ok: true, terrain: '' }
  if (terrains.length === 1) return { ok: true, terrain: terrains[0] }
  if (rank === undefined) return blankVerdict('alt-hardest-terrain', '18.5f-A')
  return { ok: true, terrain: rank(terrains) }
}

/** OCS 18.5f：ALT 表值与 DRM 不在正文语料，由剧本／Charts 以表函数注入。 */
export function resolveAlt(input: { roll: number; modifiers: number; table: (adjusted: number) => string }): {
  adjusted: number
  result: string
} {
  const adjusted = input.roll + input.modifiers
  return { adjusted, result: input.table(adjusted) }
}

/** OCS 18.5h：ALT 登陆后战斗单位可移动 1/2 MA；未做 ALT 的港口登陆不能登陆后移动。 */
export function postLandingMovementFactor(input: { altPerformed: boolean }): number {
  return input.altPerformed ? 0.5 : 0
}

/** OCS 18.5h：ALT 登陆前可用「单独单位法」免费获得燃料补给。 */
export function postLandingFreeFuel(input: { altPerformed: boolean }): boolean {
  return input.altPerformed
}
