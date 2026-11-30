import type { CompiledRuleSet } from '@ocs-eastern/series/contracts/ruleset'
import type { Side } from '@ocs-eastern/series/state-types'
import { compileProbeRuleset } from '../../work/index.ts'
import { SMOKE_HEXES, SMOKE_MAP } from './data/map.ts'
import { SMOKE_SETUP, type SmokeUnit } from './data/setup.ts'
import { SMOKE_PROVIDES, smokeScenarioOverlay } from './overlay.ts'

export interface OpenedSmoke {
  readonly rules: CompiledRuleSet
  readonly firstSide: Side
  readonly units: readonly SmokeUnit[]
  readonly map: typeof SMOKE_MAP
}

// 演练开局：编译三层规则集并校验初设落位；缺 provide 或图外单位直接失败。
export function openSmokeScenario(): OpenedSmoke {
  const rules = compileProbeRuleset({
    scenario: smokeScenarioOverlay(),
    requiredProvides: SMOKE_PROVIDES,
  })
  const hexIds = new Set(SMOKE_HEXES.map((hex) => hex.id))
  for (const unit of SMOKE_SETUP.units) {
    if (!hexIds.has(unit.hex)) throw new Error(`初设单位 ${unit.id} 落在图外 ${unit.hex}`)
  }
  if (new Set(SMOKE_SETUP.units.map((unit) => unit.side)).size !== 2) {
    throw new Error('初设必须双方各至少 1 个单位')
  }
  return Object.freeze({
    rules,
    firstSide: SMOKE_SETUP.firstSide,
    units: SMOKE_SETUP.units,
    map: SMOKE_MAP,
  })
}

export { SMOKE_HEXES, SMOKE_MAP } from './data/map.ts'
export { SMOKE_SETUP } from './data/setup.ts'
export { SMOKE_PROVIDES, smokeScenarioOverlay } from './overlay.ts'
