import type { Overlay } from '@ocs-eastern/series/contracts/ruleset'

// 剧本 overlay 模板：只覆盖专规 add 的键、追加本局判定并补齐 provides。
// id 必须是「两位序号-kebab」；codePrefix 必须是 s<前两位>:。
export const SCENARIO_ID = '00-smoke'
export const SCENARIO_RULE_PREFIX = 'EXW S00'
export const SCENARIO_CODE_PREFIX = 's00:'

export function scenarioOverlay(): Overlay {
  return Object.freeze({
    layer: 'scenario',
    id: SCENARIO_ID,
    rulePrefix: SCENARIO_RULE_PREFIX,
    codePrefix: SCENARIO_CODE_PREFIX,
    constants: {
      // 仅覆盖专规 add 的键；通规固定值与通规表不得在此改。
      'example.specialCost': { value: 0, rule: 'EXW S00 p.1' },
    },
    judges: {
      entryCheck: {
        rule: 'EXW S00 p.2',
        veto: (facts) => {
          const { to } = facts as { to?: string }
          return to === 'reserved'
            ? { code: 's00:entry-reserved', message: '本局保留该格' }
            : null
        },
      },
    },
    // 清单 provides 列出的名称必须在这里全部出现，否则开局失败。
    provides: {
      weather: 'dry',
      opening: true,
      reinforcements: [],
      victory: { axis: 0, soviet: 0 },
      map: 'map-id',
      oob: 'oob-id',
    },
  })
}
