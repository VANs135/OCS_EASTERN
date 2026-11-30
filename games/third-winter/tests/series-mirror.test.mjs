import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'node:test'
import { SERIES_CONSTANTS } from '@ocs-eastern/series/constants'

// 通规常量与清单在 TS / GDScript 两侧必须同键、同值、同条款。
const godotConstantsPath = fileURLToPath(new URL('../godot/scripts/rules/series/constants.gd', import.meta.url))
const workManifestPath = fileURLToPath(new URL('../work.json', import.meta.url))

function parseGodotConstants(source) {
  const entries = new Map()
  for (const match of source.matchAll(/"([^"]+)":\s*\{"value":\s*([^,]+),\s*"rule":\s*"([^"]+)"/g)) {
    const value = match[2].trim()
    entries.set(match[1], { value: value === 'true' ? true : value === 'false' ? false : Number(value), rule: match[3] })
  }
  return entries
}

test('GDScript constants mirror the TypeScript registry', () => {
  const mirror = parseGodotConstants(readFileSync(godotConstantsPath, 'utf8'))
  assert.deepEqual([...mirror.keys()].sort(), Object.keys(SERIES_CONSTANTS).sort())
  for (const [key, entry] of Object.entries(SERIES_CONSTANTS)) {
    assert.deepEqual(mirror.get(key), { value: entry.value, rule: entry.rule }, `${key} 两侧不一致`)
  }
})

test('work manifest capabilities cover every playable scenario requirement', () => {
  const work = JSON.parse(readFileSync(workManifestPath, 'utf8'))
  for (const scenario of work.scenarios) {
    if (scenario.status !== 'playable') continue
    const path = fileURLToPath(new URL(`../${scenario.path}`, import.meta.url))
    assert.ok(existsSync(path), `${scenario.scenarioId} 缺少清单`)
    const manifest = JSON.parse(readFileSync(path, 'utf8'))
    for (const rule of manifest.requiredSeriesRules) {
      assert.ok(work.capabilities.includes(rule), `${scenario.scenarioId} 要求的 ${rule} 未登记为作品能力`)
    }
  }
})
