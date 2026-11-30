// 演练地图：3 格直线。这里只描述盘面数据，不含规则判定。
export interface SmokeHex {
  readonly id: string
  readonly terrain: 'clear' | 'woods'
  readonly neighbors: readonly string[]
}

export const SMOKE_HEXES: readonly SmokeHex[] = Object.freeze([
  Object.freeze({ id: 'h1', terrain: 'clear', neighbors: Object.freeze(['h2']) }),
  Object.freeze({ id: 'h2', terrain: 'woods', neighbors: Object.freeze(['h1', 'h3']) }),
  Object.freeze({ id: 'h3', terrain: 'clear', neighbors: Object.freeze(['h2']) }),
])

export const SMOKE_MAP = Object.freeze({ id: 'probe-mini-3hex', hexes: SMOKE_HEXES })
