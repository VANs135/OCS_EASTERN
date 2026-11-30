import type { Side } from '../state-types.ts'
import type { Phase } from '../turn.ts'
import { zocAffectsAction } from '../zoc.ts'
import type { NavalVerdict } from './types.ts'

/** OCS v4.3 19.0a–e 港口容量、伤害、修理与补给源。 */

export interface PortState {
  id?: string
  hex: string
  control: Side
  /** 印刷容量，单位 SP（OCS 12.1a：1SP = 4T）。 */
  printedCapacitySp: number
  /** OCS 19.0b：命中 0–4。 */
  hits: number
  /** OCS 19.0e：是否由剧本指定为补给源。 */
  isSupplySource?: boolean
  lstPort?: boolean
  /** 专属伤害记录轨：按命中数给出容量，单位 T（OCS 19.0b）。 */
  damageTrack?: readonly number[]
}

/** OCS 19.0a：每阶段装载／卸载额度与单件超容例外。 */
export interface PortLedger {
  loadUsedT: number
  unloadUsedT: number
  singleUnitExceptionUsed: boolean
}

/** OCS 19.0b：一个港口累积的命中数不能超过 4。 */
export const PORT_MAX_HITS = 4

/**
 * OCS 19.0b + Charts 港口伤害：命中 0–4 对应 100/80/60/40/20%。
 * ⚠ 该百分比来源为 OCR 文本，需以 OCS Charts v4.3 原件核对（留白 port-ratio-ocr）；
 * 调用方可注入 ratios 覆盖。
 */
export const PORT_CAPACITY_RATIO: readonly number[] = [1, 0.8, 0.6, 0.4, 0.2]

export function emptyPortLedger(): PortLedger {
  return { loadUsedT: 0, unloadUsedT: 0, singleUnitExceptionUsed: false }
}

/** OCS 19.0b：有专属伤害记录轨的港口按记录轨；其余按百分比降容并取整到最近 T。 */
export function portCapacityT(port: PortState, ratios: readonly number[] = PORT_CAPACITY_RATIO): number {
  if (port.lstPort === true) return 4
  const hits = Math.max(0, Math.min(PORT_MAX_HITS, port.hits))
  if (port.damageTrack) return port.damageTrack[hits] ?? 0
  const ratio = ratios[hits] ?? ratios[ratios.length - 1] ?? 0
  return Math.round(port.printedCapacitySp * 4 * ratio)
}

export function portCapacitySp(port: PortState, ratios: readonly number[] = PORT_CAPACITY_RATIO): number {
  return portCapacityT(port, ratios) / 4
}

/** OCS 19.0a：港口格有敌方 ZOC 时停运，容量为零。 */
export function portShutdown(input: { enemyZoc: boolean }): boolean {
  return input.enemyZoc
}

/**
 * OCS 19.0a：停运港口容量为零；追溯补给可用己方单位抵消 ZOC，海运不能抵消。
 * 复用 4.5a 的 portSupply／shipping 可抵消策略。
 */
export function portCapacityForAction(input: {
  port: PortState
  enemyZoc: boolean
  zocNegatedByFriendly?: boolean
  action: 'sealift' | 'trace'
  ratios?: readonly number[]
}): number {
  const policy = input.action === 'sealift' ? 'shipping' : 'portSupply'
  if (zocAffectsAction(policy, input.enemyZoc, input.zocNegatedByFriendly === true)) return 0
  return portCapacityT(input.port, input.ratios)
}

/**
 * OCS 19.0a：每阶段装载与卸载共用一个容量额度；
 * 容量 > 0 时允许用全部容量装载或卸载单独一个战斗单位（即使超出当前容量），
 * 且这是该阶段唯一一次装载或卸载。
 */
export function canUsePortCapacity(input: {
  port: PortState
  ledger: PortLedger
  cargoT: number
  cargoIsSingleCombatUnit?: boolean
  direction: 'load' | 'unload'
  enemyZoc?: boolean
  action?: 'sealift' | 'trace'
  ratios?: readonly number[]
}): NavalVerdict & { capacityT?: number; singleUnitException?: boolean } {
  const capacityT = portCapacityForAction({
    port: input.port,
    enemyZoc: input.enemyZoc === true,
    action: input.action ?? 'sealift',
    ratios: input.ratios,
  })
  if (capacityT <= 0) return { ok: false, rule: '19.0a', reason: '港口停运或容量为零', capacityT }
  if (input.ledger.singleUnitExceptionUsed) {
    return { ok: false, rule: '19.0a', reason: '本阶段已使用单件超容例外', capacityT }
  }
  const used = input.ledger.loadUsedT + input.ledger.unloadUsedT
  const remaining = capacityT - used
  if (input.cargoT <= remaining) {
    return { ok: true, rule: '19.0a', capacityT, singleUnitException: false }
  }
  if (used === 0 && input.cargoIsSingleCombatUnit === true) {
    return { ok: true, rule: '19.0a', capacityT, singleUnitException: true }
  }
  return { ok: false, rule: '19.0a', reason: '超过港口本阶段剩余容量', capacityT }
}

export function applyPortUsage(
  ledger: PortLedger,
  usage: { direction: 'load' | 'unload'; cargoT: number; singleUnitException?: boolean },
): PortLedger {
  return {
    loadUsedT: ledger.loadUsedT + (usage.direction === 'load' ? usage.cargoT : 0),
    unloadUsedT: ledger.unloadUsedT + (usage.direction === 'unload' ? usage.cargoT : 0),
    singleUnitExceptionUsed: ledger.singleUnitExceptionUsed || usage.singleUnitException === true,
  }
}

/** OCS 19.0b：命中累积，上限 4。 */
export function applyPortHits(port: PortState, hits: number): PortState {
  return { ...port, hits: Math.max(0, Math.min(PORT_MAX_HITS, port.hits + hits)) }
}

/**
 * OCS 19.0c：移动阶段，至少 1RE、战斗模式且不移动的战斗单位可造成 1 次命中；
 * 工程兵也可执行。每回合每港最多 1 次。
 */
export function canReducePort(input: {
  phase: Phase
  unit: { re: number; mode: string; moved?: boolean; engineer?: boolean }
  reducedThisTurn?: boolean
}): NavalVerdict {
  if (input.phase !== 'movement') return { ok: false, rule: '19.0c', reason: '主动缩减只在移动阶段' }
  if (input.reducedThisTurn === true) return { ok: false, rule: '19.0c', reason: '该港口本回合已主动缩减过' }
  if (input.unit.moved === true) return { ok: false, rule: '19.0c', reason: '执行单位本阶段不能移动' }
  if (input.unit.engineer !== true) {
    if (input.unit.re < 1) return { ok: false, rule: '19.0c', reason: '至少需要 1RE' }
    if (input.unit.mode !== 'combat') return { ok: false, rule: '19.0c', reason: '必须处于战斗模式' }
  }
  return { ok: true, rule: '19.0c' }
}

/** OCS 19.0d：移动阶段，每个具工程能力的单位可修理 1 次命中，费用 1SP；每港每回合只能被修理一次。 */
export function canRepairPort(input: {
  phase: Phase
  engineer: boolean
  spAvailable: number
  repairedThisTurn?: boolean
}): NavalVerdict {
  if (input.phase !== 'movement') return { ok: false, rule: '19.0d', reason: '港口修理只在移动阶段' }
  if (!input.engineer) return { ok: false, rule: '19.0d', reason: '只有具工程能力的单位可以修理' }
  if (input.repairedThisTurn === true) return { ok: false, rule: '19.0d', reason: '该港口本回合已被修理过' }
  if (input.spAvailable < 1) return { ok: false, rule: '19.0d', reason: '修理 1 次命中需支付 1SP' }
  return { ok: true, rule: '19.0d' }
}

/** OCS 19.0d：修理一次命中；以印刷容量为上限由命中数不小于 0 保证。 */
export function repairPort(port: PortState, input: { spCost?: number } = {}): { port: PortState; spSpent: number } {
  const spSpent = input.spCost ?? 1
  return { port: { ...port, hits: Math.max(0, port.hits - 1) }, spSpent }
}

/**
 * OCS 9.14h：可攻击单位进入敌方港口格即夺取，可立即用于海运与追溯补给源。
 * ⬜ 原文未说命中／容量是否重置，保留原值并登记留白 port-capture-reset。
 */
export function capturePort(port: PortState, control: Side): PortState & { blank: 'port-capture-reset' } {
  return { ...port, control, blank: 'port-capture-reset' }
}

/** OCS 18.4f-A：LST 港口不能成为轰炸目标。 */
export function portIsBombardable(port: Pick<PortState, 'lstPort'>): boolean {
  return port.lstPort !== true
}

/** OCS 18.4f-B：敌方可攻击单位进入 LST 港口格时将其摧毁。 */
export function lstPortDestroyedOnEnemyEntry(port: Pick<PortState, 'lstPort'>): boolean {
  return port.lstPort === true
}

/**
 * OCS 19.0e：剧本指定为补给源的港口；容量 <1SP（4T）或停运则失去资格。
 * 追溯补给的 ZOC 可由己方单位抵消（19.0a）。
 */
export function portSupplySourceHexes(
  ports: readonly PortState[],
  facts: {
    enemyZocAt?: (port: PortState) => boolean
    negatedAt?: (port: PortState) => boolean
    ratios?: readonly number[]
  } = {},
): string[] {
  return ports
    .filter((port) => port.isSupplySource === true)
    .filter((port) => {
      const enemyZoc = facts.enemyZocAt?.(port) ?? false
      const negated = facts.negatedAt?.(port) ?? false
      if (zocAffectsAction('portSupply', enemyZoc, negated)) return false
      return portCapacityT(port, facts.ratios) >= 4
    })
    .map((port) => port.hex)
}
