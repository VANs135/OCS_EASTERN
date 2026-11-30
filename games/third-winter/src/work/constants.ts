import { ARMY_HQ_SUPPLY_CAP_PER_TURN } from './judges/axis-hq.ts'
import { BARRAGE_MARKER_RECOVERY_TURNS, VOLGA_ADVANCE_RE_LIMIT } from './judges/combat-special.ts'
import { TTW_HEDGEHOG_MAX_LEVEL } from './judges/campaign/fortification.ts'
import { VICTORY_CITY_VP } from './judges/campaign/victory.ts'
import { volgaHexsidePhaseLimitRe } from './judges/campaign/volga-movement.ts'
import {
  TTW_MAX_OFFENSIVE_FRONTS, TTW_OFFENSIVE_MAX_TURNS, TTW_OFFENSIVE_MIN_TURNS, TTW_REGROUPING_MIN_TURNS,
} from './judges/front-posture.ts'
import {
  KESSEL_FREE_MOVE_MAX_HEXES, KESSEL_FREE_MOVE_RADIUS, KESSEL_RETURN_TURNS,
} from './judges/kessel-hq.ts'
import { KG_MAX_RE } from './judges/kg.ts'
import {
  RVGK_ENTER_DISTANCE, RVGK_FORCED_EXIT_DISTANCE, RVGK_FORCED_EXIT_PLACE_RADIUS,
  RVGK_INDEPENDENT_RE_PER_TANK_HQ, RVGK_MARKER_AXIS_DISTANCE, RVGK_MARKER_RAIL_RE, RVGK_RELEASE_DISTANCE,
} from './judges/rvgk.ts'
import { STE_COUNT } from './judges/ste.ts'

// 第三冬专规常量登记：值仍由各专规模块提供，这里只补条款来源并交给 overlay 编译。
// 通规常量不在此重复；专规只 add 本作键，不覆盖 packages/series 的固定值。
export interface WorkConstant {
  readonly value: number
  readonly rule: string
}

export const WORK_CONSTANTS = {
  'ttw.rvgk.markerRailRe': { value: RVGK_MARKER_RAIL_RE, rule: 'TTW SR §3.5a' },
  'ttw.rvgk.markerAxisDistance': { value: RVGK_MARKER_AXIS_DISTANCE, rule: 'TTW SR §3.5a' },
  'ttw.rvgk.enterDistance': { value: RVGK_ENTER_DISTANCE, rule: 'TTW SR §3.5c' },
  'ttw.rvgk.forcedExitDistance': { value: RVGK_FORCED_EXIT_DISTANCE, rule: 'TTW SR §3.5d' },
  'ttw.rvgk.forcedExitPlaceRadius': { value: RVGK_FORCED_EXIT_PLACE_RADIUS, rule: 'TTW SR §3.5d' },
  'ttw.rvgk.releaseDistance': { value: RVGK_RELEASE_DISTANCE, rule: 'TTW SR §3.5d' },
  'ttw.rvgk.independentRePerTankHq': { value: RVGK_INDEPENDENT_RE_PER_TANK_HQ, rule: 'TTW SR §3.5d' },
  'ttw.kessel.returnTurns': { value: KESSEL_RETURN_TURNS, rule: 'TTW SR §2.3a' },
  'ttw.kessel.freeMoveRadius': { value: KESSEL_FREE_MOVE_RADIUS, rule: 'TTW SR §2.3a' },
  'ttw.kessel.freeMoveMaxHexes': { value: KESSEL_FREE_MOVE_MAX_HEXES, rule: 'TTW SR §2.3a' },
  'ttw.kg.maxRe': { value: KG_MAX_RE, rule: 'TTW SR §2.4e' },
  'ttw.axisHq.supplyCapPerTurn': { value: ARMY_HQ_SUPPLY_CAP_PER_TURN, rule: 'TTW SR §2.3b' },
  'ttw.air.barrageRecoveryTurns': { value: BARRAGE_MARKER_RECOVERY_TURNS, rule: 'TTW SR §3.4b' },
  'ttw.volga.advanceReLimit': { value: VOLGA_ADVANCE_RE_LIMIT, rule: 'TTW SR §1.4c' },
  'ttw.volga.hexsidePhaseLimitRe': { value: volgaHexsidePhaseLimitRe, rule: 'TTW SR §1.4b' },
  'ttw.hedgehog.maxLevel': { value: TTW_HEDGEHOG_MAX_LEVEL, rule: 'TTW SR §1.1b' },
  'ttw.ste.count': { value: STE_COUNT, rule: 'TTW SR §3.6' },
  'ttw.front.maxOffensive': { value: TTW_MAX_OFFENSIVE_FRONTS, rule: 'TTW SR §3.3c' },
  'ttw.front.offensiveMinTurns': { value: TTW_OFFENSIVE_MIN_TURNS, rule: 'TTW SR §3.3e' },
  'ttw.front.offensiveMaxTurns': { value: TTW_OFFENSIVE_MAX_TURNS, rule: 'TTW SR §3.3e' },
  'ttw.front.regroupingMinTurns': { value: TTW_REGROUPING_MIN_TURNS, rule: 'TTW SR §3.3e' },
  'ttw.victory.cityVp': { value: VICTORY_CITY_VP, rule: 'TTW SR §5.0a' },
} as const satisfies Record<string, WorkConstant>

export type WorkConstantKey = keyof typeof WORK_CONSTANTS
