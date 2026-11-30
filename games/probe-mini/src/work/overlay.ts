import type { Overlay } from '@ocs-eastern/series/contracts/ruleset'
import { WORK_CONSTANTS } from './constants.ts'
import { workJudges } from './judges.ts'

// 演练专规覆盖：只 add 本作常量、注册本作判定，不写通规默认值，也不感知剧本。
export const PROBE_WORK_ID = 'probe-mini'
export const PROBE_RULE_PREFIX = 'PBM SR'
export const PROBE_CODE_PREFIX = 'pbm:'

export function probeWorkOverlay(): Overlay {
  return Object.freeze({
    layer: 'work',
    id: PROBE_WORK_ID,
    rulePrefix: PROBE_RULE_PREFIX,
    codePrefix: PROBE_CODE_PREFIX,
    constants: Object.fromEntries(
      Object.entries(WORK_CONSTANTS).map(([key, entry]) => [key, { add: entry.value, rule: entry.rule }]),
    ),
    judges: workJudges,
  })
}
