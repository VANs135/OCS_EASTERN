import { allowsBarrageSource } from '../fire-timing.ts'
import type { Phase } from '../turn.ts'
import { blankVerdict } from './blanks.ts'
import type { NavalVerdict } from './types.ts'

/** OCS v4.3 18.3 海军战斗与舰炮支援；OCS 10.0c–e、OCS 10.3 为目标分类与无补给轰炸。 */

export type NavalTarget = 'groundUnit' | 'facility' | 'ship'
export type NavalAttackSource = 'ship' | 'coastalArtillery'

/**
 * OCS 18.3a：舰船每个友方轰炸环节最多轰炸一次。
 * OCS 18.3a-B：每游戏回合舰船只能对敌方地面目标轰炸一次。
 * OCS 18.3g-A/B：岸防火炮对舰不耗补、不得与对地同阶段兼做；对地走正常火炮规则。
 * OCS 10.0e-C/E：海军轰炸只在移动／反应／进击的轰炸环节，战斗阶段禁止。
 */
export function canNavalBombard(input: {
  phase: Phase
  source: NavalAttackSource
  target: NavalTarget
  usedBarrageThisPhase?: boolean
  usedGroundBarrageThisTurn?: boolean
  usedAgainstShipsThisPhase?: boolean
}): NavalVerdict {
  if (input.usedBarrageThisPhase === true) {
    return { ok: false, rule: '18.3a', reason: '该舰本阶段已轰炸过' }
  }

  if (input.source === 'ship') {
    if (!allowsBarrageSource(input.phase, 'naval')) {
      return { ok: false, rule: '10.0e', reason: '海军轰炸只允许在移动／反应／进击阶段' }
    }
    if (input.target === 'groundUnit') {
      if (input.usedGroundBarrageThisTurn === true) {
        return { ok: false, rule: '18.3a-B', reason: '该舰本回合已对地面单位轰炸过' }
      }
      return { ok: true, rule: '18.3a' }
    }
    // 🔶 设施是否属于「地面目标」原文未明说，暂不套用 18.3a-B，登记留白。
    if (input.target === 'facility') return { ok: true, rule: '18.3b', blank: 'naval-facility-turn-limit' }
    return { ok: true, rule: '18.3a' }
  }

  if (input.target === 'ship') {
    if (!allowsBarrageSource(input.phase, 'naval')) {
      return { ok: false, rule: '10.0e', reason: '海军轰炸只允许在移动／反应／进击阶段' }
    }
    if (input.usedGroundBarrageThisTurn === true) {
      return { ok: false, rule: '18.3g-A', reason: '岸防火炮本回合已轰炸地面目标，不能再炸舰' }
    }
    return { ok: true, rule: '18.3g-A' }
  }

  if (!allowsBarrageSource(input.phase, 'artillery')) {
    return { ok: false, rule: '10.0e', reason: '岸防火炮对地轰炸按正常火炮阶段限制' }
  }
  if (input.usedAgainstShipsThisPhase === true) {
    return { ok: false, rule: '18.3g-B', reason: '同一阶段内不得既炸舰又炸地' }
  }
  return { ok: true, rule: '18.3g-B' }
}

/**
 * OCS 18.3b + Charts 对地减损行：舰船对地面单位 1/2（含 [1/2]）改 DG、1 改 1/2、2 改 1。
 * 对设施不降效。
 */
export function navalGroundBarrageResult(code: string, target: 'groundUnit' | 'facility'): {
  code: string
  converted: boolean
} {
  if (target === 'facility') return { code, converted: false }
  if (code === '1/2' || code === '[1/2]') return { code: 'DG', converted: true }
  if (code === '1') return { code: '1/2', converted: true }
  if (code === '2') return { code: '1', converted: true }
  return { code, converted: false }
}

/**
 * OCS 18.3c-B/C：攻击飞机轰炸值 ×2；所有攻击单位轰炸值合计后除以目标防护值（未印 = 1）。
 * 不拆分单个轰炸单位的战斗值由调用方保证。
 */
export function antiShipVolleyStrength(
  attackers: readonly { source: 'ship' | 'air' | 'coastalArtillery'; bombardment: number }[],
  defense = 1,
): number {
  if (!(defense > 0)) throw new Error('Ship defense must be positive')
  const total = attackers.reduce((sum, attacker) => sum + attacker.bombardment * (attacker.source === 'air' ? 2 : 1), 0)
  return total / defense
}

/** OCS 18.3c：舰船目标由攻击方选择；OCS 18.3c-D：登陆艇随机，且整堆合并视为一个单独舰船。 */
export function antiShipTargetRule(input: {
  kind: 'ship' | 'carrier' | 'landingCraft' | 'dukw' | 'lst'
}): { selectBy: 'attacker' | 'random'; consolidatedAsOneShip?: boolean } {
  if (input.kind === 'ship' || input.kind === 'carrier') return { selectBy: 'attacker' }
  return { selectBy: 'random', consolidatedAsOneShip: true }
}

/** OCS 18.3e：鱼雷机只能炸舰、永远不能炸陆地目标。 */
export function torpedoBomberTargetAllowed(input: {
  target: 'ship' | 'carrier' | 'landingCraft' | 'dukw' | 'lst' | 'groundUnit' | 'facility'
  landingCraftCountsAsShip?: boolean
}): NavalVerdict {
  if (input.target === 'groundUnit' || input.target === 'facility') {
    return { ok: false, rule: '18.3e', reason: '鱼雷轰炸机永远不能对陆地目标轰炸' }
  }
  if (input.target === 'ship' || input.target === 'carrier') return { ok: true, rule: '18.3e' }
  if (input.landingCraftCountsAsShip === true) return { ok: true, rule: '18.3c-D' }
  return blankVerdict('torpedo-vs-landingcraft', '18.3e')
}

/** OCS 18.3c：同一阶段内每艘舰船最多被一次轰炸选为目标；同格任务次数不限。 */
export function canTargetShipThisPhase(input: { targetedThisPhase?: boolean }): NavalVerdict {
  if (input.targetedThisPhase === true) {
    return { ok: false, rule: '18.3c', reason: '该舰本阶段已被选为轰炸目标' }
  }
  return { ok: true, rule: '18.3c' }
}

/**
 * OCS 18.3f：舰船防空值计入对该格的所有空军轰炸任务，不只是以该舰为目标的任务。
 * 同格多舰的叠加方式原文未说明，必须由调用方注入聚合函数。
 */
export function hexShipAa(
  values: readonly number[],
  aggregate?: (values: readonly number[]) => number,
): { ok: true; value: number; blank?: string } | { ok: false; rule: string; reason: string; blank: string } {
  if (values.length === 0) return { ok: true, value: 0 }
  if (values.length === 1) return { ok: true, value: values[0] }
  if (aggregate === undefined) return blankVerdict('ship-aa-stacking', '18.3f')
  return { ok: true, value: aggregate(values) }
}

/**
 * OCS 18.3g-C：舰船轰炸岸防火炮时始终视为「有观察员」；
 * 军力损失结果直接摧毁岸防火炮单位，DG 结果忽略。
 */
export function resolveShipBombardVsCoastalArtillery(input: { stepLoss?: number; dg?: boolean }): {
  destroyed: boolean
  dgIgnored: boolean
} {
  return { destroyed: (input.stepLoss ?? 0) > 0, dgIgnored: input.dg === true }
}
