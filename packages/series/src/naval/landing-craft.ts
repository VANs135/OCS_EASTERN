import type { Phase } from '../turn.ts'
import type { LandingCraftKind, NavalVerdict } from './types.ts'

/** OCS v4.3 18.4 登陆艇（含 DUKW、LST）。 */

export interface LandingCraftState {
  id?: string
  kind: LandingCraftKind
  hex: string
  /** OCS 18.4d：当前点数，可拆分／合并。 */
  points: number
  capacity: number
  /** OCS 18.4e：DUKW 双形态。 */
  transportForm?: 'landingCraft' | 'transportPoint'
  remainingMa?: number
  lstPort?: boolean
  deployedPhase?: Phase
}

/** OCS 18.4a：登陆艇不计入堆叠。 */
export function landingCraftCountsForStacking(): false {
  return false
}

/** OCS 18.4b：登陆艇为慢速舰（10 格／阶段）；DUKW 每阶段 8 格。 */
export function landingCraftMovementBudget(kind: LandingCraftKind): number {
  return kind === 'dukw' ? 8 : 10
}

/** OCS 18.1e/OCS 18.4b：与舰船相同，在移动、反应、进击三个阶段都可移动。 */
export function landingCraftMovePhases(): readonly Phase[] {
  return ['movement', 'reaction', 'exploitation']
}

/**
 * OCS 18.4c：可装载战斗单位、SP 和运输点数，不得超过容量；装载无移动费用，
 * 只能在港口格进行，货物装载前不能移动过。
 * OCS 18.4e-C：DUKW 作为运输点数时只能装载 SP。
 * cargoT 为 4.7 的运输当量；cargoFormAllowed 注入 14.9c 的货类限制。
 */
export function canLoadLandingCraft(input: {
  craft: { kind: LandingCraftKind; points: number; transportForm?: 'landingCraft' | 'transportPoint' }
  cargoT: number
  cargoKind?: 'unit' | 'sp' | 'transportPoint'
  inPortHex: boolean
  cargoMoved?: boolean
  cargoFormAllowed?: boolean
}): NavalVerdict {
  if (!input.inPortHex) return { ok: false, rule: '18.4c', reason: '只能在港口格装载' }
  if (input.cargoMoved === true) return { ok: false, rule: '18.4c', reason: '货物装载前不能移动过' }
  if (input.craft.kind === 'dukw' && input.craft.transportForm === 'transportPoint' && input.cargoKind !== 'sp') {
    return { ok: false, rule: '18.4e-C', reason: 'DUKW 作为运输点数时只能装载 SP' }
  }
  if (input.cargoFormAllowed === false) return { ok: false, rule: '14.9c', reason: '该货类不能由登陆艇运输' }
  if (input.cargoT > input.craft.points) {
    return { ok: false, rule: '18.4c', reason: `超过登陆艇剩余容量 ${input.craft.points}` }
  }
  return { ok: true, rule: '18.4c' }
}

/**
 * OCS 18.4e：登陆艇 → 运输点必须 ALT 掷骰并结束移动，剩余 MA ×3（满 MA 8 → 24）；
 * 运输点 → 登陆艇不需要 ALT，MA ÷3。
 * 原文未规定不能整除时的取整，登记留白 dukw-ma-rounding。
 */
export function dukwFormSwitch(input: {
  to: 'landingCraft' | 'transportPoint'
  remainingMa: number
}): { requiresAlt: boolean; endsMovement: boolean; remainingMa: number; mayReuseCargoAltRoll?: boolean; blank?: string } {
  if (input.to === 'transportPoint') {
    return {
      requiresAlt: true,
      endsMovement: true,
      remainingMa: input.remainingMa * 3,
      mayReuseCargoAltRoll: true,
    }
  }
  const ma = input.remainingMa / 3
  return {
    requiresAlt: false,
    endsMovement: false,
    remainingMa: ma,
    ...(Number.isInteger(ma) ? {} : { blank: 'dukw-ma-rounding' }),
  }
}

/** OCS 18.4f：只有在沿海或河口格的 LST 才能转换为港口；同格有另一个港口时不能转换。 */
export function canConvertLstToPort(input: {
  kind: LandingCraftKind
  terrain: 'coastal' | 'riverMouth' | 'other'
  anotherPortInHex?: boolean
}): NavalVerdict {
  if (input.kind !== 'lst') return { ok: false, rule: '18.4f', reason: '只有 LST 可以转换为港口' }
  if (input.terrain !== 'coastal' && input.terrain !== 'riverMouth') {
    return { ok: false, rule: '18.4f', reason: '只有沿海或河口格的 LST 可以转换' }
  }
  if (input.anotherPortInHex === true) {
    return { ok: false, rule: '18.4f-F', reason: '同格已有另一个港口，不能转换' }
  }
  return { ok: true, rule: '18.4f' }
}

/** OCS 18.4f-A–F：LST 港口的固定属性。 */
export function lstPortProfile(): {
  printedCapacitySp: 1
  isSupplySource: true
  bombardable: false
  destroyOnEnemyEntry: true
  movable: false
  convertibleBack: false
  activeInDeploymentPhase: false
} {
  return {
    printedCapacitySp: 1,
    isSupplySource: true,
    bombardable: false,
    destroyOnEnemyEntry: true,
    movable: false,
    convertibleBack: false,
    activeInDeploymentPhase: false,
  }
}

/**
 * OCS 18.3d-B：每命中一次登陆艇损失 1 点；LST 命中转换为减点登陆艇；
 * 同格所有登陆艇同时承受一次 DG。点数归零即摧毁（点数化处理的直接结果）。
 */
export function applyLandingCraftHit(craft: LandingCraftState): {
  craft: LandingCraftState
  destroyed: boolean
  convertedFromLst: boolean
  dgAllLandingCraftInHex: true
} {
  const convertedFromLst = craft.kind === 'lst'
  const points = Math.max(0, craft.points - 1)
  return {
    craft: { ...craft, kind: convertedFromLst ? 'landingCraft' : craft.kind, points },
    destroyed: points <= 0,
    convertedFromLst,
    dgAllLandingCraftInHex: true,
  }
}
