import {
  compileRuleset, SERIES_VERSION, type CompiledRuleSet, type Overlay,
} from '@ocs-eastern/series/contracts/ruleset'
import { probeWorkOverlay } from './overlay.ts'

// 演练专规入口：通规默认 + 本作 overlay；剧本覆盖按需传入，运行期不按剧本编号分支。
export interface ProbeRulesetOptions {
  readonly scenario?: Overlay | null
  readonly seriesTables?: Readonly<Record<string, unknown>>
  readonly requiredProvides?: readonly string[]
}

export function compileProbeRuleset(options: ProbeRulesetOptions = {}): CompiledRuleSet {
  return compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: probeWorkOverlay(),
    scenario: options.scenario ?? null,
    seriesTables: options.seriesTables,
    requiredProvides: options.requiredProvides,
  })
}

export { WORK_CONSTANTS, type WorkConstantKey } from './constants.ts'
export { PROBE_CODE_PREFIX, PROBE_WORK_ID, probeWorkOverlay } from './overlay.ts'
