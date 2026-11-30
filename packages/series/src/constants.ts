import {
  AIRBASE_BUILD_COST_TOKENS, AIRBASE_BUILD_ON_STRIP_COST_TOKENS, AIRBASE_MAX_LEVEL, AIRSTRIP_BUILD_COST_TOKENS,
} from './airfield-work.ts'
import type { Layer } from './contracts/ruleset.ts'
import { FUEL_FORMATION_SP, FUEL_HQ_SP, FUEL_SINGLE_UNIT_T } from './fuel.ts'

// OCS v4.3 通规常量登记表（作品/剧本中立）。
// 每个值带条款来源；专规与剧本只能通过 contracts/ruleset.ts 的 overlay 覆盖，
// 覆盖范围由 overridableAt 声明，空数组表示通规固定值（例如 CRT、堆叠上限）。
// GDScript 镜像：games/third-winter/godot/scripts/rules/series/constants.gd（同键、同值、同条款）。

export type ConstantValue = number | string | boolean

export interface SeriesConstant {
  readonly value: ConstantValue
  readonly rule: string
  /** 允许覆盖的层；缺省为空，表示专规与剧本都不得改。 */
  readonly overridableAt?: readonly Layer[]
}

export const SERIES_CONSTANTS = {
  // §4.8a：移动阶段末每格战斗单位 10 RE 上限。
  'stacking.combatReLimit': { value: 10, rule: 'OCS v4.3 §4.8a' },
  // §12.4：防御战斗补给，整堆 ≤1 RE 付 1T，否则 2T。
  'combat.defenderSupplySmallT': { value: 1, rule: 'OCS v4.3 §12.4' },
  'combat.defenderSupplyLargeT': { value: 2, rule: 'OCS v4.3 §12.4' },
  // §12.5c：编队法/HQ 法各 1 SP，单单位法每单位 1T。
  'fuel.formationSp': { value: FUEL_FORMATION_SP, rule: 'OCS v4.3 §12.5c-A' },
  'fuel.hqSp': { value: FUEL_HQ_SP, rule: 'OCS v4.3 §12.5c-B' },
  'fuel.singleUnitT': { value: FUEL_SINGLE_UNIT_T, rule: 'OCS v4.3 §12.5c-C' },
  // §8.1a：每枚突袭攻方 3 MP。
  'overrun.costMp': { value: 3, rule: 'OCS v4.3 §8.1a' },
  // §9.4e：攻方 ×2 地形效果遇同级或更高反坦克时降为 ×1.5。
  'combat.antiTank.downgradeFactor': { value: 1.5, rule: 'OCS v4.3 §9.4e' },
  // §15.2–15.4：机场等级上限、修建与升级费用、简易跑道费用。
  'airbase.maxLevel': { value: AIRBASE_MAX_LEVEL, rule: 'OCS v4.3 §15.2–15.4' },
  'airbase.buildCostTokens': { value: AIRBASE_BUILD_COST_TOKENS, rule: 'OCS v4.3 §15.2–15.4' },
  'airbase.buildOnStripCostTokens': { value: AIRBASE_BUILD_ON_STRIP_COST_TOKENS, rule: 'OCS v4.3 §15.2–15.4' },
  'airbase.stripBuildCostTokens': { value: AIRSTRIP_BUILD_COST_TOKENS, rule: 'OCS v4.3 §15.2–15.4' },
  // §18.1f：普通舰 20 格／阶段，慢速 10 格；受损单舰转 10，多舰保持原速。
  'naval.speed.fast': { value: 20, rule: 'OCS v4.3 §18.1f' },
  'naval.speed.slow': { value: 10, rule: 'OCS v4.3 §18.1f' },
  'naval.speed.damagedSingle': { value: 10, rule: 'OCS v4.3 §18.1f' },
  // §18.4b：登陆艇慢速 10 格，DUKW 8 格。
  'naval.speed.dukw': { value: 8, rule: 'OCS v4.3 §18.4b' },
  // §18.1e：每格 1MP。
  'naval.stepMp': { value: 1, rule: 'OCS v4.3 §18.1e' },
  // §18.2b：受损航母只整备 2 架。
  'naval.carrier.damagedRefit': { value: 2, rule: 'OCS v4.3 §18.2b' },
  // §18.4f：LST 港口印刷容量 1SP。
  'naval.lstPort.capacitySp': { value: 1, rule: 'OCS v4.3 §18.4f' },
  // §18.4e：登陆艇 → 运输点时剩余 MA ×3。
  'naval.dukw.formMultiplier': { value: 3, rule: 'OCS v4.3 §18.4e' },
  // §18.6a：滩头突击攻击单位总 RE 上限 3；虚拟格边地形 ×1/2。
  'naval.beachAssault.reLimit': { value: 3, rule: 'OCS v4.3 §18.6a' },
  'naval.beachAssault.virtualFactor': { value: 0.5, rule: 'OCS v4.3 §18.6a' },
  // §18.5h：ALT 登陆后移动 1/2 MA。
  'naval.postLanding.movementFactor': { value: 0.5, rule: 'OCS v4.3 §18.5h' },
  // §19.0b：港口命中上限 4。
  'port.maxHits': { value: 4, rule: 'OCS v4.3 §19.0b' },
  // §19.0e：补给源港口至少 1SP（4T）。
  'port.supplyMinT': { value: 4, rule: 'OCS v4.3 §19.0e' },
} satisfies Record<string, SeriesConstant>

export type SeriesConstantKey = keyof typeof SERIES_CONSTANTS

export interface SeriesTable {
  readonly rule: string
  /** 允许覆盖的层；缺省为空，剧本不得改通规表。 */
  readonly overridableAt?: readonly Layer[]
}

// 通规表只登记"有哪些表、依据哪条"；表值由数据层装载后交给 compileRuleset。
export const SERIES_TABLES = {
  crt: { rule: 'OCS v4.3 §9.9' },
  barrage: { rule: 'OCS v4.3 §9.4' },
  facility: { rule: 'OCS v4.3 §13.8d' },
  alt: { rule: 'OCS v4.3 §18.5f' },
  portDamage: { rule: 'OCS v4.3 §19.0b' },
} satisfies Record<string, SeriesTable>

export type SeriesTableId = keyof typeof SERIES_TABLES
