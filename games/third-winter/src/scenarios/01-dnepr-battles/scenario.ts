import type { CampaignScenario } from '../../scenario-types.ts'

// TTW Scenarios p.1；中文剧本册「第聂伯河战役」。初设天气与首方取自 01 剧本开局盘面。
export const dnieperBattlesScenario: CampaignScenario = {
  id: '01-dnepr-battles',
  name: '第聂伯河战役',
  status: 'playable',
  opening: { weather: { ground: 'dry', flight: 'normal' }, first: 'soviet' },
  turnCount: 63,
  requiredCapabilities: ['ground.terrain-cost', 'ground.modes', 'ground.stacking', 'supply.trace', 'supply.attrition'],
  initialSetup: { source: 'match/dnieper-opening.ts', entry: 'prepareDnieperBoard' },
  reinforcement: { source: 'match/dnieper-reinforcement.ts', entry: 'dnieperReinforcementContext' },
  victory: { source: 'ttw/campaign/victory.ts', entry: 'campaignVictoryOutcome' },
  terrain: { source: 'ttw/ground-terrain.ts', entry: 'ttwGroundCellCost' },
  oob: { source: 'import/unit-v2.ts', entry: 'loadThirdWinterV2Units' },
}
