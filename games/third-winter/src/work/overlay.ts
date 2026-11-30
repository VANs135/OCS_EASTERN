import type { Overlay } from '@ocs-eastern/series/contracts/ruleset'
import { WORK_CONSTANTS } from './constants.ts'
import { workJudges } from './judges/index.ts'

// 第三冬作品专规覆盖：只 add 本作常量、注册本作判定，不写通规默认值。
// 剧本覆盖由 scenarios/<id> 另行编译；这里不按剧本编号分支。
export const THIRD_WINTER_WORK_ID = 'third-winter'
export const THIRD_WINTER_RULE_PREFIX = 'TTW SR'
export const THIRD_WINTER_CODE_PREFIX = 'ttw:'

export function thirdWinterOverlay(): Overlay {
  return Object.freeze({
    layer: 'work',
    id: THIRD_WINTER_WORK_ID,
    rulePrefix: THIRD_WINTER_RULE_PREFIX,
    codePrefix: THIRD_WINTER_CODE_PREFIX,
    constants: Object.fromEntries(
      Object.entries(WORK_CONSTANTS).map(([key, entry]) => [key, { add: entry.value, rule: entry.rule }]),
    ),
    judges: workJudges,
  })
}
