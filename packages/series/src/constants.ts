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
} satisfies Record<string, SeriesTable>

export type SeriesTableId = keyof typeof SERIES_TABLES
