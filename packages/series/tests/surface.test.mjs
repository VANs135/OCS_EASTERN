import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'node:test'
import {
  SERIES_CAPABILITIES, SERIES_CAPABILITY_IDS, SERIES_CONTRACT_SOURCE,
  SERIES_MANIFEST_CODE_PREFIX, SERIES_RULESET_CODES, isSeriesCapability, manifestCode,
} from '../src/contracts/surface.ts'

// 通规对外面：能力点与 Godot RULES 同键同来源，拒绝码与真实抛出点一致，作品清单只引用已登记能力。
const srcRoot = fileURLToPath(new URL('../src/', import.meta.url))
const rulesetPath = fileURLToPath(new URL('../src/contracts/ruleset.ts', import.meta.url))
const manifestPath = fileURLToPath(new URL('../src/contracts/manifest.ts', import.meta.url))
const godotRulesetPath = fileURLToPath(new URL(
  '../../../games/third-winter/godot/scripts/rules/series/ruleset.gd', import.meta.url))
const workManifestPath = fileURLToPath(new URL('../../../games/third-winter/work.json', import.meta.url))

test('capability registry is frozen, unique and points at real series modules', () => {
  assert.ok(Object.isFrozen(SERIES_CAPABILITY_IDS))
  assert.equal(new Set(SERIES_CAPABILITY_IDS).size, SERIES_CAPABILITY_IDS.length)
  assert.deepEqual([...SERIES_CAPABILITY_IDS], Object.keys(SERIES_CAPABILITIES))
  for (const id of SERIES_CAPABILITY_IDS) {
    const entry = SERIES_CAPABILITIES[id]
    assert.ok(entry.source.startsWith('OCS v4.3 '), `${id} 缺少通规条款前缀`)
    assert.ok(entry.window.trim() !== '', `${id} 缺少启用窗口`)
    assert.ok(existsSync(`${srcRoot}${entry.module}.ts`), `${id} 的实现模块 ${entry.module}.ts 不存在`)
    assert.ok(isSeriesCapability(id))
  }
  assert.equal(isSeriesCapability('ground.unknown'), false)
})

test('capability registry mirrors Godot RULES source and window', { skip: !existsSync(godotRulesetPath) }, () => {
  const source = readFileSync(godotRulesetPath, 'utf8')
  const idByName = new Map()
  for (const [, name, id] of source.matchAll(/const\s+([A-Z_]+)\s*:=\s*"([a-z]+(?:\.[a-z-]+)+)"/g)) {
    idByName.set(name, id)
  }
  const rules = new Map()
  for (const [, name, ruleSource, window] of source.matchAll(
    /([A-Z_]+):\s*\{\s*"source":\s*"([^"]+)",\s*"window":\s*"([^"]+)"/g,
  )) {
    rules.set(name, { source: ruleSource, window })
  }
  assert.equal(idByName.size, SERIES_CAPABILITY_IDS.length)
  for (const [name, id] of idByName) {
    const godot = rules.get(name)
    assert.ok(godot !== undefined, `Godot RULES 缺少 ${name}`)
    assert.deepEqual(godot, {
      source: SERIES_CAPABILITIES[id].source,
      window: SERIES_CAPABILITIES[id].window,
    }, id)
  }
})

test('ruleset rejection registry matches every code thrown by contracts/ruleset.ts', () => {
  const source = readFileSync(rulesetPath, 'utf8')
  const thrown = new Set([...source.matchAll(/['"](series:ruleset-[a-z-]+)['"]/g)].map((match) => match[1]))
  assert.deepEqual([...thrown].sort(), Object.keys(SERIES_RULESET_CODES).sort())
  for (const [code, entry] of Object.entries(SERIES_RULESET_CODES)) {
    assert.equal(entry.layer, 'series', code)
    assert.equal(entry.source, SERIES_CONTRACT_SOURCE, code)
    assert.ok(entry.mean.trim() !== '', `${code} 缺少失败条件`)
  }
})

test('manifest rejection family is the only prefix emitted by contracts/manifest.ts', () => {
  const source = readFileSync(manifestPath, 'utf8')
  assert.ok(source.includes('series:manifest-${field}'))
  assert.equal(manifestCode('workId'), `${SERIES_MANIFEST_CODE_PREFIX}workId`)
  const emitted = new Set([...source.matchAll(/series:manifest-[A-Za-z${}.]+/g)].map((match) => match[0]))
  assert.deepEqual([...emitted], ['series:manifest-${field}'])
})

test('third-winter manifests only name registered capabilities', { skip: !existsSync(workManifestPath) }, () => {
  const work = JSON.parse(readFileSync(workManifestPath, 'utf8'))
  assert.deepEqual([...work.capabilities].sort(), [...SERIES_CAPABILITY_IDS].sort())
  for (const entry of work.scenarios) {
    const path = fileURLToPath(new URL(`../../../games/third-winter/${entry.path}`, import.meta.url))
    const scenario = JSON.parse(readFileSync(path, 'utf8'))
    for (const rule of scenario.requiredSeriesRules) {
      assert.ok(isSeriesCapability(rule), `${scenario.scenarioId} 引用了未登记的 ${rule}`)
    }
  }
})
