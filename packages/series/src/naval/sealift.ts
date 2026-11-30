import { transportEquivalentOf, type RailCargo } from '../rail-transport.ts'
import type { Phase } from '../turn.ts'
import type { NavalVerdict } from './types.ts'

/** OCS v4.3 19.0f 海运（抽象运输；海军单位不使用）。 */

export interface SealiftPortFacts {
  friendly: boolean
  capacityT: number
  /** OCS 19.0f-F：港口格敌方 ZOC 禁止使用海运容量，不可抵消。 */
  enemyZoc: boolean
}

/** OCS 19.0f-E：每点海运容量运输 1SP 当量（运输当量见 4.7）。 */
export function sealiftCost(cargo: readonly RailCargo[]): number {
  return cargo.reduce((sum, item) => sum + transportEquivalentOf(item), 0)
}

/**
 * OCS 19.0f：剧本给出 Sea Cap > 0；只在移动阶段；海运单位处于移动模式；
 * 出发／到达港均为友方港口、无敌方 ZOC 且容量足够；
 * 单位海运前后均不能移动。
 * 本作 Sea Cap = 0（TTW 1.1c）时整条不启动，由 seaCap 参数表达。
 */
export function canSealift(input: {
  phase: Phase
  seaCap: number
  seaCapUsed?: number
  mode: string
  movedBefore?: boolean
  movedAfter?: boolean
  origin: SealiftPortFacts
  destination: SealiftPortFacts
  cargo: readonly RailCargo[]
}): NavalVerdict & { cost: number } {
  const cost = sealiftCost(input.cargo)
  if (input.seaCap <= 0) {
    return { ok: false, rule: '19.0f', reason: '本剧本海运容量为 0，海运不启动', cost }
  }
  if (input.phase !== 'movement') {
    return { ok: false, rule: '19.0f-B', reason: '海运容量只能在移动阶段使用', cost }
  }
  if (input.mode !== 'move') {
    return { ok: false, rule: '19.0f-A', reason: '海运单位必须处于移动模式', cost }
  }
  if (input.movedBefore === true || input.movedAfter === true) {
    return { ok: false, rule: '19.0f-C', reason: '单位海运前后均不能移动', cost }
  }
  if (!input.origin.friendly || !input.destination.friendly) {
    return { ok: false, rule: '19.0f', reason: '出发港与到达港都必须是友方港口', cost }
  }
  if (input.origin.enemyZoc || input.destination.enemyZoc) {
    return { ok: false, rule: '19.0f-F', reason: '港口格敌方 ZOC 禁止使用海运容量', cost }
  }
  const remaining = input.seaCap - (input.seaCapUsed ?? 0)
  if (cost > remaining) {
    return { ok: false, rule: '19.0f-E', reason: '超过本阶段剩余海运容量', cost }
  }
  if (cost > input.origin.capacityT || cost > input.destination.capacityT) {
    return { ok: false, rule: '19.0a', reason: '超过出发港或到达港容量', cost }
  }
  return { ok: true, rule: '19.0f', cost }
}

/** OCS 19.0f-B：海运容量按方每阶段记账。 */
export function applySealift(used: number, cost: number): number {
  return used + cost
}
