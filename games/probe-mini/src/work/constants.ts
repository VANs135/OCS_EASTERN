// 演练专规常量：本作新增键，供剧本层覆盖以证明三层来源。
export const WORK_CONSTANTS = {
  'pbm.entry.maxPerPhase': { value: 1, rule: 'PBM SR §1.1' },
} as const

export type WorkConstantKey = keyof typeof WORK_CONSTANTS
