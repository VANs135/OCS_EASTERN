import type { JudgeOverride } from '@ocs-eastern/series/contracts/ruleset'

export interface EntryFacts {
  readonly from: string
  readonly to: string
  readonly side: 'axis' | 'soviet'
}

// 专规判定：进入点不得等于出发点。拒绝码用作品前缀，由编译期核对。
export const workJudges: Readonly<Record<string, JudgeOverride>> = Object.freeze({
  entryCheck: {
    rule: 'PBM SR §1.2',
    veto: (facts) => {
      const { from, to } = facts as EntryFacts
      return from === to
        ? { code: 'pbm:entry-origin', message: '进入点不得等于出发点' }
        : null
    },
  },
})
