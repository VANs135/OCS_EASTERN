import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'node:test'
import { validateScenarioManifest, validateWorkManifest } from '@ocs-eastern/series/contracts/manifest'
import { SERIES_CAPABILITY_IDS } from '@ocs-eastern/series/contracts/surface'
import { nextSupplyPhaseObligation } from '@ocs-eastern/series/supply-progress'
import { advancePlayerTurn, actingSide, playerPhases } from '@ocs-eastern/series/turn'
import { compileProbeRuleset } from '../src/work/index.ts'
import {
  SMOKE_HEXES, SMOKE_SETUP, openSmokeScenario, smokeScenarioOverlay,
} from '../src/scenarios/00-smoke/index.ts'

// 阶段 5 最小演练：只写 work/scenario 数据与覆盖，不改 packages/series。
const workPath = fileURLToPath(new URL('../work.json', import.meta.url))
const scenarioPath = fileURLToPath(new URL('../scenarios/00-smoke/scenario.json', import.meta.url))

test('manifests validate against the series capability registry', () => {
  const work = validateWorkManifest(JSON.parse(readFileSync(workPath, 'utf8')))
  assert.equal(work.workId, 'probe-mini')
  assert.equal(work.series.version, '4.3')
  assert.deepEqual([...work.capabilities].sort(), [...SERIES_CAPABILITY_IDS].sort())

  const scenario = validateScenarioManifest(
    JSON.parse(readFileSync(scenarioPath, 'utf8')), work.workId, SERIES_CAPABILITY_IDS)
  assert.equal(scenario.scenarioId, '00-smoke')
  assert.equal(scenario.status, 'playable')
  assert.ok(scenario.requiredSeriesRules.includes('ground.terrain-cost'))
  assert.deepEqual(
    [...scenario.provides].sort(),
    Object.keys(smokeScenarioOverlay().provides ?? {}).sort(),
  )
})

test('opening compiles all three layers and places both sides on the map', () => {
  const opened = openSmokeScenario()
  assert.equal(opened.firstSide, 'axis')
  assert.equal(opened.units.length, 2)
  assert.deepEqual([...new Set(opened.units.map((unit) => unit.side))].sort(), ['axis', 'soviet'])
  for (const unit of opened.units) {
    assert.ok(SMOKE_HEXES.some((hex) => hex.id === unit.hex), `${unit.id} 不在演练地图`)
  }
  assert.equal(opened.map.hexes.length, 3)
})

test('constants keep series, work add and scenario override provenance', () => {
  const workOnly = compileProbeRuleset()
  assert.deepEqual({ ...workOnly.constant('pbm.entry.maxPerPhase') }, {
    value: 1,
    layer: 'work',
    rule: 'PBM SR §1.1',
  })
  assert.deepEqual({ ...workOnly.constant('stacking.combatReLimit') }, {
    value: 10,
    layer: 'series',
    rule: 'OCS v4.3 §4.8a',
  })

  const opened = openSmokeScenario()
  assert.deepEqual({ ...opened.rules.constant('pbm.entry.maxPerPhase') }, {
    value: 0,
    layer: 'scenario',
    rule: 'PBM S00 p.1',
  })
  assert.deepEqual(opened.rules.describe().judges.entryCheck.map((entry) => entry.layer),
    ['work', 'scenario'])
})

test('veto chain refuses with the layer prefix and leaves legal entries alone', () => {
  const { rules } = openSmokeScenario()
  assert.equal(rules.veto('entryCheck', { from: 'h1', to: 'h1', side: 'axis' })?.code,
    'pbm:entry-origin')
  const forbidden = rules.veto('entryCheck', { from: 'h1', to: 'h2', side: 'axis' })
  assert.deepEqual({ ...forbidden }, {
    code: 's00:entry-forbidden',
    message: '演练格 h2 本阶段关闭',
    layer: 'scenario',
    rule: 'PBM S00 p.2',
  })
  assert.equal(rules.veto('entryCheck', { from: 'h2', to: 'h3', side: 'axis' }), null)
  assert.equal(rules.veto('unknownHook', {}), null)
})

test('a full game turn advances phases and sides then returns control', () => {
  let cursor = { first: 'axis', phasing: 'axis', phase: playerPhases[0] }
  const seen = []
  for (let step = 0; step < 16; step += 1) {
    const actor = actingSide(cursor.phasing, cursor.phase)
    seen.push({ side: cursor.phasing, phase: cursor.phase, actor })
    cursor = advancePlayerTurn(cursor, actor)
  }
  assert.equal(cursor, null)
  assert.equal(seen.length, 16)
  assert.deepEqual(seen.slice(0, 8).map((entry) => entry.phase), [...playerPhases])
  assert.deepEqual(seen.slice(8).map((entry) => entry.phase), [...playerPhases])
  assert.deepEqual([...new Set(seen.slice(0, 8).map((entry) => entry.side))], ['axis'])
  assert.deepEqual([...new Set(seen.slice(8).map((entry) => entry.side))], ['soviet'])
  assert.equal(seen[4].actor, 'soviet')
  assert.equal(seen[12].actor, 'axis')

  assert.throws(() => advancePlayerTurn(
    { first: 'axis', phasing: 'axis', phase: 'movement' }, 'soviet'))
})

test('supply obligations run recovery, feeding, attrition then complete', () => {
  const progress = { recoverySettled: false, feedingSettled: false, pendingAttrition: ['h2'] }
  assert.deepEqual(nextSupplyPhaseObligation(progress), { kind: 'recovery' })
  assert.deepEqual(nextSupplyPhaseObligation({ ...progress, recoverySettled: true }),
    { kind: 'feeding' })
  assert.deepEqual(
    nextSupplyPhaseObligation({ ...progress, recoverySettled: true, feedingSettled: true }),
    { kind: 'attrition', hex: 'h2' },
  )
  assert.deepEqual(nextSupplyPhaseObligation({
    recoverySettled: true, feedingSettled: true, pendingAttrition: [],
  }), { kind: 'complete' })
  assert.deepEqual(SMOKE_SETUP.units.map((unit) => unit.id), ['ax-1', 'sv-1'])
})
