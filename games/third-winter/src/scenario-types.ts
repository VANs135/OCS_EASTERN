import type { Side } from '@ocs-eastern/series/state-types'

/** 剧本初设：首方与开局天气；天气键与 TTW 1.4b / 1.8 口径一致。 */
export interface ScenarioOpening {
  readonly weather: { readonly ground: 'dry' | 'mud' | 'freeze' | 'thaw'; readonly flight: 'normal' | 'limited' | 'none' }
  readonly first: Side
}

/** 剧本内既有实现的引用。`source` 相对 `games/third-winter/src`，`entry` 为导出名。 */
export interface ScenarioReference {
  readonly source: string
  readonly entry?: string
}

/** 剧本声明：初设、增援、胜利、地形与编成均以引用指向现有实现，待阶段 3 后续搬入剧本包。 */
export interface CampaignScenario {
  readonly id: string
  readonly name: string
  readonly status: 'playable' | 'declared'
  readonly opening: ScenarioOpening
  readonly turnCount: number
  readonly requiredCapabilities: readonly string[]
  readonly initialSetup: ScenarioReference
  readonly reinforcement: ScenarioReference
  readonly victory: ScenarioReference
  readonly terrain: ScenarioReference
  readonly oob: ScenarioReference
}
