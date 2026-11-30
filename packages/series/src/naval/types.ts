import type { Side } from '../state-types.ts'

/**
 * OCS v4.3 18–19 海军／港口通规模块的公共类型。
 * 作品专规与剧本只通过参数、谓词或数据注入，不在本目录写死任何作品例外。
 */

export type ShipKind = 'ship' | 'carrier'
export type LandingCraftKind = 'landingCraft' | 'dukw' | 'lst'
export type NavalKind = ShipKind | LandingCraftKind

export type SpeedClass = 'fast' | 'slow'
export type ShipDamage = 'none' | 'damaged' | 'sunk'

/** 通规判定结果；blank 指向原文未写明、需作品／剧本裁定的条目。 */
export type NavalVerdict =
  | { ok: true; rule?: string; blank?: string }
  | { ok: false; rule: string; reason: string; blank?: string }

export interface ShipState {
  id?: string
  kind: ShipKind
  side: Side
  hex: string
  speedClass: SpeedClass
  /** OCS 18.1f：受损的多舰算子（驱逐舰、巡洋舰）保持正常速度。 */
  multiShip?: boolean
  damage: ShipDamage
  dg?: boolean
}
