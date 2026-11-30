import type { Phase } from '../turn.ts'
import type { NavalVerdict } from './types.ts'

/** OCS v4.3 18.6 滩头突击（BA）。 */

/**
 * OCS 18.6a-A：滩头突击在友方战斗阶段结算；攻击单位必须处于战斗模式、
 * 堆叠在同一格、总计不超过 3RE（登陆艇不计入攻击单位 RE）。
 */
export function canBeachAssault(input: {
  phase: Phase
  attackers: readonly { mode: string; re: number; hex: string }[]
}): NavalVerdict {
  if (input.phase !== 'combat') return { ok: false, rule: '18.6a', reason: '滩头突击只在战斗阶段结算' }
  if (input.attackers.length === 0) return { ok: false, rule: '18.6a', reason: '没有攻击单位' }
  const hex = input.attackers[0].hex
  if (input.attackers.some((unit) => unit.hex !== hex)) {
    return { ok: false, rule: '18.6a-A', reason: '攻击单位必须堆叠在同一格' }
  }
  if (input.attackers.some((unit) => unit.mode !== 'combat')) {
    return { ok: false, rule: '18.6a-A', reason: '攻击单位必须处于战斗模式' }
  }
  const totalRe = input.attackers.reduce((sum, unit) => sum + unit.re, 0)
  if (totalRe > 3) return { ok: false, rule: '18.6a-A', reason: '攻击单位总计不能超过 3RE' }
  return { ok: true, rule: '18.6a-A' }
}

/** OCS 18.6a-B：战斗补给只能从同格或相邻格装载 SP 的登陆艇上拖取。 */
export function beachAssaultSupplyAllowed(input: { craftInHexSp: number; craftAdjacentSp: number }): {
  ok: true
  spAvailable: number
} | { ok: false; rule: string; reason: string } {
  const spAvailable = input.craftInHexSp + input.craftAdjacentSp
  if (spAvailable <= 0) {
    return { ok: false, rule: '18.6a-B', reason: '同格或相邻格登陆艇上没有可用的 SP' }
  }
  return { ok: true, spAvailable }
}

/**
 * OCS 18.6a-F：攻击时存在虚拟格边地形使所有单位 ×1/2；
 * 防御方可以选择该虚拟地形，或 9.4b 的格内地形。
 */
export function beachAssaultTerrain(input: {
  inHexTerrainFactor?: number
  defenderChoice?: 'virtual' | 'inHex'
}): { factor: number; source: 'virtual' | 'inHex' } {
  if (input.defenderChoice === 'inHex' && input.inHexTerrainFactor !== undefined) {
    return { factor: input.inHexTerrainFactor, source: 'inHex' }
  }
  return { factor: 0.5, source: 'virtual' }
}

/** OCS 18.6a-C：所有攻击者的选项结果都必须被视为军力损失。 */
export function beachAssaultAttackerOption(): 'stepLoss' {
  return 'stepLoss'
}

/**
 * OCS 18.6a-E/G：未将防御者赶出该格 → 摧毁所有攻击单位及其登陆艇；
 * 成功 → 可保留进击标记，但不能与已经登陆的攻击单位一同战斗。
 */
export function beachAssaultOutcome(input: { defendersCleared: boolean }): {
  destroyAttackers: boolean
  destroyLandingCraft: boolean
  attackersMayKeepExploit: boolean
  mayCombineWithLandedUnits: boolean
} {
  return {
    destroyAttackers: !input.defendersCleared,
    destroyLandingCraft: !input.defendersCleared,
    attackersMayKeepExploit: input.defendersCleared,
    mayCombineWithLandedUnits: false,
  }
}

/** OCS 18.6b：防御方须在掷骰、展示战斗单位、支付补给之前决定改按 ALT 结算，且不可撤销。 */
export function canDefenderChooseAlt(input: {
  phase: Phase
  beforeDice: boolean
  beforeUnitDisplay: boolean
  beforeSupplyPayment: boolean
}): NavalVerdict {
  if (input.phase !== 'combat') return { ok: false, rule: '18.6b', reason: '改选 ALT 只发生在滩头突击结算前' }
  if (!input.beforeDice) return { ok: false, rule: '18.6b', reason: '掷骰后不能再改选 ALT' }
  if (!input.beforeUnitDisplay) return { ok: false, rule: '18.6b', reason: '展示战斗单位后不能再改选 ALT' }
  if (!input.beforeSupplyPayment) return { ok: false, rule: '18.6b', reason: '支付补给后不能再改选 ALT' }
  return { ok: true, rule: '18.6b' }
}

/** OCS 18.6b：防御方改选 ALT 后，防御者无论结果如何都被摧毁；攻击方推进，无登陆后移动，不耗补给。 */
export function defenderAltOutcome(): {
  defendersDestroyed: true
  noPostLandingMovement: true
  noSupplyCost: true
  attackersAdvance: true
} {
  return { defendersDestroyed: true, noPostLandingMovement: true, noSupplyCost: true, attackersAdvance: true }
}

/** OCS 18.6a-H：若防御者已被轰炸全灭，则改为按 ALT 结算，但没有登陆后移动。 */
export function allDefendersBombedAlt(): { resolveAsAlt: true; noPostLandingMovement: true } {
  return { resolveAsAlt: true, noPostLandingMovement: true }
}
