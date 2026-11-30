import type { CampaignScenario } from '../../scenario-types.ts'

// TTW 剧本手册中文版 pp.62–64「装甲防御」；本仓库剧本编号 09。
// 全程封冻、有限飞行，苏军先手；第 5 回合结束（1944-01-19）。
export const kirovogradArmorDefenseScenario: CampaignScenario = {
  id: '09-kirovograd-armor-defense',
  name: '基洛沃格勒装甲防御',
  status: 'declared',
  opening: { weather: { ground: 'freeze', flight: 'limited' }, first: 'soviet' },
  turnCount: 5,
  requiredCapabilities: ['ground.terrain-cost', 'ground.modes', 'ground.stacking', 'supply.trace', 'supply.attrition'],
  initialSetup: { source: 'match/kirovograd-opening.ts', entry: 'prepareKirovogradOpening' },
  reinforcement: { source: 'import/kirovograd-scenario.ts', entry: 'loadKirovogradScenario' },
  victory: { source: 'ttw/campaign/kirovograd.ts', entry: 'kirovogradOutcome' },
  terrain: { source: 'ttw/ground-terrain.ts', entry: 'ttwGroundCellCost' },
  oob: { source: 'import/unit-v2.ts', entry: 'loadThirdWinterV2Units' },
}
