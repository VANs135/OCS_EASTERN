import type { CampaignScenario } from '../../scenario-types.ts'

// TTW Scenarios pp.53–56「瓶中蝎」；本仓库剧本编号 08（科尔松口袋）。
// 第 1 回合固定苏军先手，天气冻结、飞行受限，与蝎图回合轨一致。
export const korsunPocketScenario: CampaignScenario = {
  id: '08-korsun-pocket',
  name: '科尔松口袋',
  status: 'playable',
  opening: { weather: { ground: 'freeze', flight: 'limited' }, first: 'soviet' },
  turnCount: 8,
  requiredCapabilities: ['ground.terrain-cost', 'ground.modes', 'ground.stacking', 'supply.trace', 'supply.attrition'],
  initialSetup: { source: 'match/scorpion-setup.ts', entry: 'prepareScorpionOpening' },
  reinforcement: { source: 'match/scorpion-reinforcement.ts', entry: 'scorpionScheduledArrivals' },
  victory: { source: 'ttw/scorpion/victory.ts', entry: 'scorpionFinalVictory' },
  terrain: { source: 'ttw/scorpion/terrain-cost.ts', entry: 'scorpionStepCost' },
  oob: { source: 'import/scorpion-unit-sources.ts', entry: 'loadScorpionUnits' },
}
