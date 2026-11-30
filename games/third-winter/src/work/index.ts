import {
  compileRuleset, SERIES_VERSION, type CompiledRuleSet, type Overlay,
} from '@ocs-eastern/series/contracts/ruleset'
import { thirdWinterOverlay } from './overlay.ts'

// 第三冬专规集入口：通规默认 + 本作 overlay（剧本覆盖按需传入）。
// 编译结果冻结；剧本层只通过 Overlay 覆盖，不在运行期按剧本编号分支。
export interface ThirdWinterRulesetOptions {
  readonly scenario?: Overlay | null
  readonly seriesTables?: Readonly<Record<string, unknown>>
  readonly requiredProvides?: readonly string[]
}

export function compileThirdWinterRuleset(options: ThirdWinterRulesetOptions = {}): CompiledRuleSet {
  return compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: thirdWinterOverlay(),
    scenario: options.scenario ?? null,
    seriesTables: options.seriesTables,
    requiredProvides: options.requiredProvides,
  })
}

export { thirdWinterOverlay } from './overlay.ts'
export { WORK_CONSTANTS, type WorkConstant, type WorkConstantKey } from './constants.ts'
