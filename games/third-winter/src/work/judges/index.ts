import type { JudgeOverride } from '@ocs-eastern/series/contracts/ruleset'
import { kesselFreeMovePath, type KesselFreeMoveStep } from './kessel-hq.ts'
import { ttwPointRejection, type TtwRebuildUnitFacts, type TtwReplPoint } from './campaign/rebuild.ts'
import {
  sovietMissionRestriction, type AirMission, type FrontAirCommand, type SovietAircraft,
} from './air/mission-permission.ts'
import { rvgkConsolidationAllowed } from './rvgk.ts'

// 第三冬专规判定链：只实现本作差异，能复用通规的交给 packages/series。
// 每项都带 TTW SR 条款；拒绝码统一 ttw: 前缀，由 contracts/ruleset.ts 编译期校验。

interface RebuildFacts {
  point: TtwReplPoint
  unit: Readonly<TtwRebuildUnitFacts>
  awardedAr?: number
}

interface KesselFreeMoveFacts {
  steps: readonly KesselFreeMoveStep[]
  startEast: number
  endEast: number
}

interface RvgkConsolidationFacts {
  inBox?: boolean
}

interface AirMissionFacts {
  mission: AirMission
  aircraft: readonly SovietAircraft[]
  context: { kind: 'fronts'; commands: readonly FrontAirCommand[] } | { kind: 'scorpion'; column: number }
}

export const workJudges: Readonly<Record<string, JudgeOverride>> = Object.freeze({
  /** TTW SR §1.7a：抽象补充点的适用兵种、虎式排除与 Eq AR 门槛。 */
  rebuildPoint: {
    rule: 'TTW SR §1.7a',
    veto: (facts) => {
      const { point, unit, awardedAr } = facts as RebuildFacts
      const reason = ttwPointRejection(point, unit, awardedAr)
      return reason === null ? null : { code: `ttw:${reason}`, message: reason }
    },
  },
  /** TTW SR §2.3a：Kessel 免费移动的格数、停止条件与不得再向东。 */
  kesselFreeMove: {
    rule: 'TTW SR §2.3a',
    veto: (facts) => {
      const { steps, startEast, endEast } = facts as KesselFreeMoveFacts
      const result = kesselFreeMovePath(steps, { startEast, endEast })
      const reason = result.reason ?? 'kessel-free-move-refused'
      return result.ok ? null : { code: `ttw:${reason}`, message: reason }
    },
  },
  /** TTW SR §3.5c：RVGK 盒内不得合并（OCS 13.9）。 */
  rvgkConsolidation: {
    rule: 'TTW SR §3.5c',
    veto: (facts) => {
      const { inBox } = facts as RvgkConsolidationFacts
      return inBox === true && !rvgkConsolidationAllowed()
        ? { code: 'ttw:rvgk-no-consolidation', message: 'RVGK 盒内单位不得合并' }
        : null
    },
  },
  /** TTW SR §3.2：苏军空军任务限制；剧本 08 的期限由剧本层覆盖，专规不代答。 */
  airMission: {
    rule: 'TTW SR §3.2',
    veto: (facts) => {
      const { mission, aircraft, context } = facts as AirMissionFacts
      const result = sovietMissionRestriction(mission, aircraft, context)
      if (result === null || result.startsWith('ttw:scenario-')) return null
      return { code: result, message: result }
    },
  },
})
