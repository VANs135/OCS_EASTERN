import type { Overlay } from '@ocs-eastern/series/contracts/ruleset'

// 专规 overlay 模板：只 add 本作常量、注册本作判定，不复制通规默认值。
// rulePrefix 与 work.json 的 workRules.prefix 一致；codePrefix 用作品缩写。
export const WORK_ID = 'example-work'
export const WORK_RULE_PREFIX = 'EXW SR'
export const WORK_CODE_PREFIX = 'exw:'

export function workOverlay(): Overlay {
  return Object.freeze({
    layer: 'work',
    id: WORK_ID,
    rulePrefix: WORK_RULE_PREFIX,
    codePrefix: WORK_CODE_PREFIX,
    constants: {
      // 只对本作成立的键；通规已登记的键不得 add。
      'example.specialCost': { add: 2, rule: 'EXW SR §1.1' },
    },
    judges: {
      // hook 名开放；facts 形状由本判定与调用方约定。
      entryCheck: {
        rule: 'EXW SR §1.2',
        veto: (facts) => {
          const { to } = facts as { to?: string }
          return to === 'closed'
            ? { code: 'exw:entry-closed', message: '本作关闭该格' }
            : null
        },
      },
    },
  })
}
