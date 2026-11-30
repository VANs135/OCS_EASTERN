import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { test } from 'node:test'
import { validateWorkManifest } from '@ocs-eastern/series/contracts/manifest'
import { terrainKinds as IMPORT_TERRAIN_KINDS } from '../src/import/scorpion-map.ts'
import { KESSEL_RETURN_TURNS as MATCH_KESSEL_RETURN_TURNS } from '../src/match/campaign-kessel-placement.ts'
import { RVGK_MARKER_RAIL_RE } from '../src/ttw/rvgk.ts'
import { TTW_HEDGEHOG_MAX_LEVEL } from '../src/ttw/campaign/fortification.ts'
import { ttwOrdinaryTerrainCost } from '../src/ttw/ground-terrain.ts'
import { WORK_CONSTANTS } from '../src/work/constants.ts'
import { compileThirdWinterRuleset, thirdWinterOverlay } from '../src/work/index.ts'
import { KESSEL_RETURN_TURNS as WORK_KESSEL_RETURN_TURNS } from '../src/work/judges/kessel-hq.ts'
import { RVGK_MARKER_RAIL_RE as WORK_RVGK_MARKER_RAIL_RE } from '../src/work/judges/rvgk.ts'
import { TTW_HEDGEHOG_MAX_LEVEL as WORK_TTW_HEDGEHOG_MAX_LEVEL } from '../src/work/judges/campaign/fortification.ts'
import { ttwOrdinaryTerrainCost as WORK_TTW_ORDINARY_TERRAIN_COST } from '../src/work/judges/ground-terrain.ts'
import { terrainKinds as WORK_TERRAIN_KINDS } from '../src/work/tables/terrain.ts'

// 第三冬专规集（L2）：只做覆盖与判定，旧 ttw 路径保留 re-export 壳。
const workManifestPath = fileURLToPath(new URL('../work.json', import.meta.url))
const workSourceRoot = fileURLToPath(new URL('../src/work', import.meta.url))

const rebuildUnit = { isAircraft: false, nation: 'Ge', ar: 4, isGermanTiger: false, isAlert: false }
const freeStep = { costAll: false, unbridgedVolga: false, unnegatedEzoc: false }

test('work manifest and overlay agree on id, prefix and version', () => {
  const manifest = validateWorkManifest(JSON.parse(readFileSync(workManifestPath, 'utf8')))
  const overlay = thirdWinterOverlay()
  assert.equal(overlay.layer, 'work')
  assert.equal(overlay.id, 'third-winter')
  assert.equal(overlay.id, manifest.workId)
  assert.equal(overlay.rulePrefix, manifest.workRules.prefix)
  assert.equal(overlay.codePrefix, 'ttw:')
  assert.ok(Object.keys(overlay.constants ?? {}).length > 0)
  assert.ok(Object.keys(overlay.judges ?? {}).length > 0)
})

test('compileThirdWinterRuleset keeps work overrides at the work layer', () => {
  const rules = compileThirdWinterRuleset()
  const described = rules.describe()
  assert.equal(described.workId, 'third-winter')
  assert.equal(described.scenarioId, null)
  for (const [key, entry] of Object.entries(WORK_CONSTANTS)) {
    const resolved = rules.constant(key)
    assert.equal(resolved.layer, 'work', key)
    assert.equal(resolved.value, entry.value, key)
    assert.match(resolved.rule, /^TTW SR /, key)
  }
  assert.deepEqual(described.judges.rebuildPoint?.map((entry) => entry.layer), ['work'])
})

test('work judges refuse with ttw codes and leave scenarios alone', () => {
  const rules = compileThirdWinterRuleset()
  const eq = rules.veto('rebuildPoint', { point: 'eq', unit: rebuildUnit })
  assert.equal(eq?.code, 'ttw:eq-requires-an-awarded-ar')
  assert.equal(eq?.layer, 'work')
  assert.match(eq?.rule ?? '', /^TTW SR /)
  assert.equal(rules.veto('rebuildPoint', { point: 'pax', unit: rebuildUnit }), null)

  const kessel = rules.veto('kesselFreeMove', {
    steps: [freeStep, freeStep, freeStep, freeStep, freeStep],
    startEast: 0,
    endEast: 0,
  })
  assert.equal(kessel?.code, 'ttw:kessel-free-move-max-4-hexes')

  const rvgk = rules.veto('rvgkConsolidation', { inBox: true })
  assert.equal(rvgk?.code, 'ttw:rvgk-no-consolidation')
  assert.equal(rules.veto('rvgkConsolidation', { inBox: false }), null)

  assert.equal(rules.veto('airMission', {
    mission: 'hip-shoot',
    aircraft: [{ airArmy: '2' }],
    context: { kind: 'fronts', commands: [] },
  })?.code, 'ttw:3.2a')
})

test('old ttw paths re-export the moved work modules', () => {
  assert.equal(RVGK_MARKER_RAIL_RE, WORK_RVGK_MARKER_RAIL_RE)
  assert.equal(TTW_HEDGEHOG_MAX_LEVEL, WORK_TTW_HEDGEHOG_MAX_LEVEL)
  assert.equal(ttwOrdinaryTerrainCost, WORK_TTW_ORDINARY_TERRAIN_COST)
})

test('scenario overlay wins over work and keeps provenance', () => {
  const scenario = {
    layer: 'scenario',
    id: '08-korsun-pocket',
    rulePrefix: 'TTW S08',
    codePrefix: 's08:',
    constants: {
      'ttw.kessel.freeMoveMaxHexes': { value: 2, rule: 'TTW S08 p.54' },
    },
    judges: {
      rvgkConsolidation: {
        rule: 'TTW S08 p.53',
        veto: () => null,
      },
    },
  }
  const rules = compileThirdWinterRuleset({ scenario })
  assert.deepEqual({ ...rules.constant('ttw.kessel.freeMoveMaxHexes') }, {
    value: 2,
    layer: 'scenario',
    rule: 'TTW S08 p.54',
  })
  assert.equal(rules.constant('stacking.combatReLimit').layer, 'series')
  assert.equal(rules.veto('rvgkConsolidation', { inBox: true })?.layer, 'work')
  assert.deepEqual(rules.describe().judges.rvgkConsolidation.map((entry) => entry.layer), ['work', 'scenario'])
})

test('Kessel return turns live only in the work layer', () => {
  const source = readFileSync(new URL('../src/match/campaign-kessel-placement.ts', import.meta.url), 'utf8')
  assert.ok(!/export\s+const\s+KESSEL_RETURN_TURNS\s*=/.test(source), '编排层不得重复定义 Kessel 返回回合')
  assert.equal(MATCH_KESSEL_RETURN_TURNS, WORK_KESSEL_RETURN_TURNS)
  assert.equal(MATCH_KESSEL_RETURN_TURNS, WORK_CONSTANTS['ttw.kessel.returnTurns'].value)
})

test('work terrain identifiers mirror the import layer', () => {
  assert.deepEqual([...WORK_TERRAIN_KINDS], [...IMPORT_TERRAIN_KINDS])
})

test('src/work stays inside the work layer and names no scenario', () => {
  const files = readdirSync(workSourceRoot, { recursive: true })
    .filter((entry) => typeof entry === 'string' && entry.endsWith('.ts'))
  assert.ok(files.length > 0)
  for (const relative of files) {
    const file = join(workSourceRoot, relative)
    const source = readFileSync(file, 'utf8')
    assert.ok(!/\bscenarioId\b/.test(source), `${relative} 出现 scenarioId`)
    for (const [, specifier] of source.matchAll(/\bfrom\s+['"]([^'"]+)['"]/g)) {
      assert.ok(!/(^|\/)(match|view|scenarios|import|ttw)(\/|\.ts$)/.test(specifier),
        `${relative} → ${specifier}`)
    }
  }
})
