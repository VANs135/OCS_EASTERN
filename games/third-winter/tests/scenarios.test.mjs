import assert from 'node:assert/strict'
import { existsSync } from 'node:fs'
import { test } from 'node:test'
import { openCampaignMatch } from '../src/match/campaign-match.ts'
import { dnieperBattlesScenario } from '../src/scenarios/01-dnepr-battles/scenario.ts'
import { korsunPocketScenario } from '../src/scenarios/08-korsun-pocket/scenario.ts'
import { kirovogradArmorDefenseScenario } from '../src/scenarios/09-kirovograd-armor-defense/scenario.ts'

const referenceKeys = ['initialSetup', 'reinforcement', 'victory', 'terrain', 'oob']

function assertReferencesExist(scenario) {
  for (const key of referenceKeys) {
    const reference = scenario[key]
    assert.equal(typeof reference.source, 'string', `${scenario.id}.${key}.source`)
    assert.ok(existsSync(new URL(`../src/${reference.source}`, import.meta.url)),
      `${scenario.id}.${key} points at an existing source`)
  }
}

test('01 第聂伯河战役声明携带初设、增援、胜利、地形与编成引用', () => {
  assert.equal(dnieperBattlesScenario.id, '01-dnepr-battles')
  assert.equal(dnieperBattlesScenario.status, 'playable')
  assert.deepEqual(dnieperBattlesScenario.opening,
    { weather: { ground: 'dry', flight: 'normal' }, first: 'soviet' })
  assert.equal(dnieperBattlesScenario.turnCount, 63)
  assertReferencesExist(dnieperBattlesScenario)
})

test('08 科尔松口袋声明携带初设、增援、胜利、地形与编成引用', () => {
  assert.equal(korsunPocketScenario.id, '08-korsun-pocket')
  assert.equal(korsunPocketScenario.status, 'playable')
  assert.deepEqual(korsunPocketScenario.opening,
    { weather: { ground: 'freeze', flight: 'limited' }, first: 'soviet' })
  assert.equal(korsunPocketScenario.turnCount, 8)
  assertReferencesExist(korsunPocketScenario)
})

test('09 基洛沃格勒装甲防御声明携带初设、增援、胜利、地形与编成引用', () => {
  assert.equal(kirovogradArmorDefenseScenario.id, '09-kirovograd-armor-defense')
  assert.equal(kirovogradArmorDefenseScenario.status, 'declared')
  assert.deepEqual(kirovogradArmorDefenseScenario.opening,
    { weather: { ground: 'freeze', flight: 'limited' }, first: 'soviet' })
  assert.equal(kirovogradArmorDefenseScenario.turnCount, 5)
  assertReferencesExist(kirovogradArmorDefenseScenario)
})

test('编排层使用注入的剧本对象，而不是按 scenarioId 分支', () => {
  const injected = openCampaignMatch({
    when: { scenarioId: '01-dnepr-battles', date: '1943-09-26' },
    turn: 1,
    counters: {},
    scenario: dnieperBattlesScenario,
  }, 11)
  assert.deepEqual(injected.state.opening, dnieperBattlesScenario.opening)

  const korsun = openCampaignMatch({
    when: { scenarioId: '08-korsun-pocket', date: '1944-01-26' },
    turn: 1,
    counters: {},
    scenario: korsunPocketScenario,
  }, 12)
  assert.deepEqual(korsun.state.opening, korsunPocketScenario.opening)

  const notInjected = openCampaignMatch({
    when: { scenarioId: '09-kirovograd-armor-defense', date: '1944-01-15' },
    turn: 4,
    counters: {},
  }, 13)
  assert.equal(notInjected.state.opening, undefined,
    '没有注入剧本对象时不再根据 scenarioId 猜测初设')
})
