import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { test } from 'node:test'
import { SERIES_CONSTANTS, SERIES_TABLES } from '../src/constants.ts'
import { RuleSetError, SERIES_VERSION, compileRuleset } from '../src/contracts/ruleset.ts'
import { ManifestError, validateScenarioManifest, validateWorkManifest } from '../src/contracts/manifest.ts'
import { FUEL_FORMATION_SP, FUEL_HQ_SP, FUEL_SINGLE_UNIT_T } from '../src/fuel.ts'

// OCS v4.3 通规规则集契约：三层覆盖、来源追溯、拒绝码前缀与开局 fail-fast。
const workOverlay = {
  layer: 'work',
  id: 'third-winter',
  rulePrefix: 'TTW SR',
  codePrefix: 'ttw:',
  constants: {
    'movement.volgaIceCost': { add: 2, rule: 'TTW SR §1.6' },
  },
  judges: {
    airMission: { rule: 'TTW SR §3.2', veto: () => null },
  },
  provides: { weather: { rows: 3 } },
}

const scenarioOverlay = {
  layer: 'scenario',
  id: '08-korsun-pocket',
  rulePrefix: 'TTW S08',
  codePrefix: 's08:',
  constants: {
    'movement.volgaIceCost': { value: 3, rule: 'TTW S08 p.54' },
  },
  judges: {
    airMission: {
      rule: 'TTW S08 p.53',
      veto: (facts) => (facts.date === '1944-02-01'
        ? { code: 's08:air-mission-window-closed', message: '剧本期限已过' }
        : null),
    },
  },
  provides: { victory: { levels: 3 } },
}

function expectCode(run, code) {
  assert.throws(run, (error) => error instanceof RuleSetError && error.code === code)
}

test('series constants carry a clause and refuse silent changes', () => {
  for (const [key, entry] of Object.entries(SERIES_CONSTANTS)) {
    assert.ok(entry.rule.startsWith('OCS v4.3 '), `${key} 缺少通规条款前缀`)
    assert.ok(!(entry.overridableAt ?? []).includes('scenario'), `${key} 不应允许剧本覆盖`)
  }
  assert.equal(SERIES_CONSTANTS['stacking.combatReLimit'].value, 10)
  assert.equal(SERIES_CONSTANTS['fuel.formationSp'].value, FUEL_FORMATION_SP)
  assert.equal(SERIES_CONSTANTS['fuel.hqSp'].value, FUEL_HQ_SP)
  assert.equal(SERIES_CONSTANTS['fuel.singleUnitT'].value, FUEL_SINGLE_UNIT_T)
  assert.ok(SERIES_TABLES.crt.rule.startsWith('OCS v4.3 '))
})

test('compile freezes the ruleset and reports series provenance', () => {
  const rules = compileRuleset({ seriesVersion: SERIES_VERSION })
  assert.ok(Object.isFrozen(rules))
  const limit = rules.constant('stacking.combatReLimit')
  assert.deepEqual({ ...limit }, { value: 10, layer: 'series', rule: 'OCS v4.3 §4.8a' })
  assert.ok(Object.isFrozen(limit))
  assert.deepEqual({ ...rules.table('crt') }, { value: null, layer: 'series', rule: 'OCS v4.3 §9.9' })
  const described = rules.describe()
  assert.equal(described.seriesVersion, '4.3')
  assert.equal(described.workId, null)
  assert.equal(described.scenarioId, null)
  assert.equal(described.constants['stacking.combatReLimit'].layer, 'series')
  assert.deepEqual(described.provides, [])
  assert.throws(() => rules.constant('stacking.unknown'), (error) => error.code === 'series:ruleset-unknown-key')
})

test('work adds a constant and scenario overrides it with its own clause', () => {
  const rules = compileRuleset({ seriesVersion: SERIES_VERSION, work: workOverlay, scenario: scenarioOverlay })
  assert.deepEqual({ ...rules.constant('movement.volgaIceCost') }, { value: 3, layer: 'scenario', rule: 'TTW S08 p.54' })
  const single = compileRuleset({ seriesVersion: SERIES_VERSION, work: workOverlay })
  assert.deepEqual({ ...single.constant('movement.volgaIceCost') }, { value: 2, layer: 'work', rule: 'TTW SR §1.6' })
  assert.deepEqual([...rules.describe().provides], ['weather', 'victory'])
})

test('compile rejects unknown keys, layer swaps and clause-prefix drift', () => {
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: { ...workOverlay, constants: { 'combat.newRule': { value: 1, rule: 'TTW SR §9.1' } } },
  }), 'series:ruleset-unknown-constant')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: workOverlay,
    scenario: { ...scenarioOverlay, layer: 'work', codePrefix: 'ttw:' },
  }), 'series:ruleset-layer')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: { ...workOverlay, constants: { 'movement.volgaIceCost': { add: 2, rule: 'OCS v4.3 §1.6' } } },
  }), 'series:ruleset-rule-prefix')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: { ...workOverlay, codePrefix: 's08:' },
  }), 'series:ruleset-code-prefix')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    scenario: { ...scenarioOverlay, codePrefix: 'ttw:' },
  }), 'series:ruleset-code-prefix')
  expectCode(() => compileRuleset({ seriesVersion: '4.2' }), 'series:ruleset-version')
})

test('overrides stay inside the declared whitelist', () => {
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    scenario: { ...scenarioOverlay, constants: { 'stacking.combatReLimit': { value: 12, rule: 'TTW S08 p.54' } } },
  }), 'series:ruleset-override-forbidden')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: { ...workOverlay, tables: { crt: { value: {}, rule: 'TTW SR §9.1' } } },
  }), 'series:ruleset-override-forbidden')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: { ...workOverlay, tables: { unknown: { value: {}, rule: 'TTW SR §9.1' } } },
  }), 'series:ruleset-table-unknown')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: { ...workOverlay, constants: { 'stacking.combatReLimit': { add: 1, rule: 'TTW SR §4.8a' } } },
  }), 'series:ruleset-constant-add-forbidden')
  expectCode(() => compileRuleset({
    seriesVersion: SERIES_VERSION,
    requiredProvides: ['victory'],
  }), 'series:ruleset-missing-provide')
})

test('veto chain runs work then scenario and pins refusal provenance', () => {
  const rules = compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: workOverlay,
    scenario: scenarioOverlay,
    requiredProvides: ['weather', 'victory'],
  })
  assert.equal(rules.veto('airMission', { date: '1944-01-28' }), null)
  const refusal = rules.veto('airMission', { date: '1944-02-01' })
  assert.deepEqual({ ...refusal }, {
    code: 's08:air-mission-window-closed',
    message: '剧本期限已过',
    layer: 'scenario',
    rule: 'TTW S08 p.53',
  })
  assert.deepEqual(rules.describe().judges.airMission.map((entry) => entry.layer), ['work', 'scenario'])
  const badCode = compileRuleset({
    seriesVersion: SERIES_VERSION,
    work: {
      ...workOverlay,
      judges: { airMission: { rule: 'TTW SR §3.2', veto: () => ({ code: 'air-mission-denied', message: '缺前缀' }) } },
    },
  })
  expectCode(() => badCode.veto('airMission', {}), 'series:ruleset-code-prefix')
})

const workManifestPath = fileURLToPath(new URL('../../../games/third-winter/work.json', import.meta.url))
const openingFixture = (scenarioId) =>
  fileURLToPath(new URL(`../../../dist/godot/${scenarioId.slice(0, 2)}-opening-data.json`, import.meta.url))

test('third-winter manifests validate and pin capability and data identity', { skip: !existsSync(workManifestPath) }, () => {
  const work = validateWorkManifest(JSON.parse(readFileSync(workManifestPath, 'utf8')))
  assert.equal(work.workId, 'third-winter')
  assert.equal(work.series.version, '4.3')
  assert.ok(work.capabilities.includes('supply.trace'))
  const declared = work.scenarios.map((entry) => entry.scenarioId)
  assert.equal(new Set(declared).size, declared.length, 'work.json 存在重复剧本登记')
  const scenarioRoot = fileURLToPath(new URL('../../../games/third-winter/scenarios', import.meta.url))
  const onDisk = readdirSync(scenarioRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory() && existsSync(join(scenarioRoot, entry.name, 'scenario.json')))
    .map((entry) => entry.name)
  assert.deepEqual([...declared].sort(), onDisk.sort(), 'work.json 登记与 scenarios/ 下的剧本声明不一致')
  for (const entry of work.scenarios) {
    const path = fileURLToPath(new URL(`../../../games/third-winter/${entry.path}`, import.meta.url))
    const scenario = validateScenarioManifest(JSON.parse(readFileSync(path, 'utf8')), work.workId, work.capabilities)
    assert.equal(scenario.scenarioId, entry.scenarioId)
    assert.equal(scenario.status, entry.status)
    const fixture = openingFixture(entry.scenarioId)
    if (scenario.data.fingerprint.startsWith('sha256:') && existsSync(fixture)) {
      const actual = createHash('sha256').update(readFileSync(fixture)).digest('hex').slice(0, 16)
      assert.equal(scenario.data.fingerprint, `sha256:${actual}`, `${entry.scenarioId} 数据指纹与初设文件不符`)
    }
  }
})

test('manifest validation fails fast on layer drift', () => {
  const valid = {
    schemaVersion: 1,
    scenarioId: '08-korsun-pocket',
    workId: 'third-winter',
    name: '瓶中蝎',
    status: 'playable',
    seriesVersion: '4.3',
    implementationVersion: 1,
    requiredSeriesRules: ['supply.trace'],
    provides: ['opening'],
    data: { version: '2026-11-30', fingerprint: 'pending' },
  }
  assert.throws(() => validateScenarioManifest({ ...valid, seriesVersion: '4.2' }, 'third-winter'),
    (error) => error instanceof ManifestError && error.code === 'series:manifest-seriesVersion')
  assert.throws(() => validateScenarioManifest({ ...valid, requiredSeriesRules: ['supply.unknown'] }, 'third-winter', ['supply.trace']),
    (error) => error instanceof ManifestError && error.code === 'series:manifest-requiredSeriesRules')
  assert.throws(() => validateScenarioManifest({ ...valid, status: 'ready' }, 'third-winter'),
    (error) => error instanceof ManifestError && error.code === 'series:manifest-status')
  assert.throws(() => validateWorkManifest({ schemaVersion: 1 }), (error) =>
    error instanceof ManifestError && error.code === 'series:manifest-workId')
})
