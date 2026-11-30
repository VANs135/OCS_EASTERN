import type { Side } from '../state-types.ts'
import type { Phase } from '../turn.ts'
import { blankVerdict } from './blanks.ts'
import type { NavalKind, NavalVerdict, ShipDamage, ShipState, SpeedClass } from './types.ts'

/**
 * OCS v4.3 18.1 通用海军。
 * 只接收规范化事实；全海域格／沿海格的定义由地图数据注入（留白 sea-hex-definitions）。
 */

/** OCS 18.1a、OCS 12.0：舰船（含登陆艇等海军单位）永远不需要补给。 */
export function shipNeedsSupply(_kind: NavalKind): false {
  return false
}

/** OCS 18.1e：舰船可在友方移动、进击与非阶段玩家的反应阶段移动，无需预备标记。 */
export function canNavalMoveInPhase(input: { side: Side; actingSide: Side; phase: Phase }): NavalVerdict {
  const { side, actingSide, phase } = input
  if (phase === 'movement' || phase === 'exploitation') {
    if (side !== actingSide) return { ok: false, rule: '18.1e', reason: '只能在本方移动／进击阶段移动' }
    return { ok: true, rule: '18.1e' }
  }
  if (phase === 'reaction') {
    if (side === actingSide) return { ok: false, rule: '18.1e', reason: '反应阶段只能由非阶段玩家移动' }
    return { ok: true, rule: '18.1e' }
  }
  return { ok: false, rule: '18.1e', reason: '舰船只在此三个阶段移动' }
}

/** OCS 18.1b、OCS 4.8c：同格舰船数量不限；不得与敌方舰船或敌方战斗单位同格。 */
export function shipStackingVerdict(input: { enemyShips?: boolean; enemyCombatUnits?: boolean }): NavalVerdict {
  if (input.enemyShips) return { ok: false, rule: '18.1b', reason: '舰船不能与敌方舰船堆叠' }
  if (input.enemyCombatUnits) return { ok: false, rule: '4.8c', reason: '舰船不能与敌方战斗单位同格' }
  return { ok: true, rule: '18.1b' }
}

/**
 * OCS 18.1c：大多数舰船只能进入全海域格；登陆艇可在沿海格及与河口相邻的格内移动。
 * 地形分类由调用方提供；原文未定义「全海域格」「沿海格」，见留白 sea-hex-definitions。
 */
export function shipTerrainAllowed(input: {
  kind: NavalKind
  isAllSeaHex: boolean
  isCoastalHex?: boolean
  isRiverMouthAdjacent?: boolean
}): NavalVerdict {
  const { kind, isAllSeaHex, isCoastalHex = false, isRiverMouthAdjacent = false } = input
  if (kind === 'ship' || kind === 'carrier') {
    if (isAllSeaHex) return { ok: true, rule: '18.1c' }
    return { ...blankVerdict('sea-hex-definitions', '18.1c'), reason: '舰船只能进入全海域格（该格未被判定为全海域格）' }
  }
  if (isAllSeaHex || isCoastalHex || isRiverMouthAdjacent) return { ok: true, rule: '18.1c' }
  return { ...blankVerdict('sea-hex-definitions', '18.1c'), reason: '登陆艇只能进入全海域格、沿海格或河口相邻格' }
}

/** OCS 18.1e：每格 1MP。 */
export function shipStepCost(): 1 {
  return 1
}

/** OCS 18.1f：普通 20 格／阶段，慢速 10 格；受损单舰转慢速，受损多舰保持原速。 */
export function shipMovementBudget(input: { speedClass: SpeedClass; damage: ShipDamage; multiShip?: boolean }): number {
  if (input.damage === 'sunk') return 0
  if (input.damage === 'damaged' && input.multiShip !== true) return 10
  return input.speedClass === 'fast' ? 20 : 10
}

/** OCS 18.1d：DG 只在拥有者清理阶段清除；DG 不改变印刷数值。 */
export function clearShipDgInCleanup(input: { phase: Phase; dg?: boolean }): boolean {
  return input.phase === 'cleanup' && input.dg === true
}

/** OCS 18.3d-C：第一次 DG 只放标记；第二次移除标记并产生一次命中。 */
export function applyShipDg(ship: ShipState): { ship: ShipState; convertedToHit: boolean } {
  if (ship.damage === 'sunk') return { ship, convertedToHit: false }
  if (ship.dg !== true) return { ship: { ...ship, dg: true }, convertedToHit: false }
  const hit = applyShipHit({ ...ship, dg: false })
  return { ship: hit.ship, convertedToHit: true }
}

/** OCS 18.3d-A：第一次命中翻面，第二次沉没；每次命中同时承受一次 DG。受损舰不可修理。 */
export function applyShipHit(ship: ShipState): { ship: ShipState; sunk: boolean; dgApplied: boolean } {
  if (ship.damage === 'sunk') return { ship, sunk: true, dgApplied: false }
  if (ship.damage === 'damaged') {
    return { ship: { ...ship, damage: 'sunk', dg: false }, sunk: true, dgApplied: false }
  }
  const damaged: ShipState = { ...ship, damage: 'damaged' }
  const dg = applyShipDg(damaged)
  return { ship: dg.ship, sunk: dg.ship.damage === 'sunk', dgApplied: !dg.convertedToHit }
}

/** OCS 18.3d：受损的舰船无法被修理。 */
export function shipRepairable(): false {
  return false
}
