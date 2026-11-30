import type { Overlay } from '@ocs-eastern/series/contracts/ruleset'

// 演练剧本覆盖：只覆盖专规 add 的键、追加本局判定并补齐 provides。
export const SMOKE_SCENARIO_ID = '00-smoke'
export const SMOKE_RULE_PREFIX = 'PBM S00'
export const SMOKE_CODE_PREFIX = 's00:'
export const SMOKE_PROVIDES = ['weather', 'opening', 'reinforcements', 'victory', 'map', 'oob'] as const

export interface SmokeEntryFacts {
  readonly to: string
}

export function smokeScenarioOverlay(): Overlay {
  return Object.freeze({
    layer: 'scenario',
    id: SMOKE_SCENARIO_ID,
    rulePrefix: SMOKE_RULE_PREFIX,
    codePrefix: SMOKE_CODE_PREFIX,
    constants: {
      'pbm.entry.maxPerPhase': { value: 0, rule: 'PBM S00 p.1' },
    },
    judges: {
      entryCheck: {
        rule: 'PBM S00 p.2',
        veto: (facts: unknown) => {
          const { to } = facts as SmokeEntryFacts
          return to === 'h2'
            ? { code: 's00:entry-forbidden', message: '演练格 h2 本阶段关闭' }
            : null
        },
      },
    },
    provides: {
      weather: 'dry',
      opening: true,
      reinforcements: [],
      victory: { axis: 0, soviet: 0 },
      map: 'probe-mini-3hex',
      oob: 'smoke-setup',
    },
  })
}
