import type { NavalVerdict, ShipDamage } from './types.ts'

/** OCS v4.3 18.2 航母。 */

/** OCS 18.2b：受损航母只能整备 2 架（与其正常容量无关）；否则按印值容量。 */
export function carrierRefitLimit(input: { damage: ShipDamage; capacity: number }): number {
  return input.damage === 'damaged' ? 2 : input.capacity
}

/**
 * OCS 18.2a–b：容量同时计入激活与非激活飞机；受损航母整备上限 2。
 * 机型限制由 OCS 18.2a 的「某些游戏」决定，以 typeAllowed 注入。
 */
export function canCarrierRefit(input: {
  damage: ShipDamage
  capacity: number
  aircraftOnboard: number
  typeAllowed?: boolean
}): NavalVerdict {
  if (input.damage === 'sunk') return { ok: false, rule: '18.2b', reason: '已沉没的航母不能整备' }
  if (input.typeAllowed === false) return { ok: false, rule: '18.2a', reason: '该机型不能使用此航母' }
  const limit = carrierRefitLimit(input)
  if (input.aircraftOnboard > limit) return { ok: false, rule: '18.2b', reason: `整备上限为 ${limit} 架` }
  return { ok: true, rule: '18.2b' }
}

/**
 * OCS 18.2d：若射程内存在任何非航母的水面舰船，则水面舰船不能炮击航母；岸防火炮不受此限。
 * 「射程内」由调用方按实际射程给出布尔事实。
 */
export function surfaceShipMayBombardCarrier(input: {
  source: 'ship' | 'coastalArtillery'
  nonCarrierSurfaceShipsInRange: boolean
}): NavalVerdict {
  if (input.source === 'coastalArtillery') return { ok: true, rule: '18.2d' }
  if (input.nonCarrierSurfaceShipsInRange) {
    return { ok: false, rule: '18.2d', reason: '射程内有非航母水面舰船，水面舰不能炮击航母' }
  }
  return { ok: true, rule: '18.2d' }
}
