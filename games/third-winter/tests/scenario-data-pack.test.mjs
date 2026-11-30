import test from 'node:test'
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFile } from 'node:fs/promises'

const packRoot = new URL('../data/scenario-pack/', import.meta.url)
const fileOrder = ['setup', 'reinforcements', 'objectives', 'terrain', 'oob', 'supplySources']

const expected = {
  '02-gotterdammerung': { number: 2, turns: 27, panels: ['A', 'B', 'C', 'D'] },
  '03-red-thunder': { number: 3, turns: 6, panels: ['A', 'C'] },
  '04-mansteins-fire-brigade': { number: 4, turns: 9, panels: ['A'] },
  '05-ii-ss-pz-corps-strike': { number: 5, turns: 6, panels: ['A'] },
  '06-rumanian-finish': { number: 6, turns: 6, panels: ['C'] },
  '07-hubes-pocket': { number: 7, turns: 8, panels: ['A'] },
}

async function readText(relative) {
  return readFile(new URL(relative, packRoot), 'utf8')
}

async function readJson(relative) {
  return JSON.parse(await readText(relative))
}

function fingerprint(text) {
  return 'sha256:' + createHash('sha256').update(text).digest('hex').slice(0, 16)
}

function hexId(at) {
  return `${at.map}${at.col}.${String(at.row).padStart(2, '0')}`
}

function scenarioFingerprint(contents) {
  return fingerprint(fileOrder.map((key) => `${key}\n${contents[key]}`).join('\n'))
}

function packFingerprint(manifest, mapFingerprints) {
  const scenarios = manifest.scenarios.map((entry) => `${entry.scenarioId}:${entry.fingerprint}`).join('\n')
  const maps = Object.keys(mapFingerprints).sort().map((panel) => `${panel}:${mapFingerprints[panel]}`).join('\n')
  return fingerprint(`${scenarios}\n${maps}`)
}

function setupRefs(setup, reinforcements) {
  const refs = new Map()
  const use = (ref, source) => {
    assert.equal(typeof ref, 'string', `ref 必须是字符串：${source}`)
    const current = refs.get(ref) ?? { uses: 0, sources: new Set() }
    current.uses += 1
    current.sources.add(source)
    refs.set(ref, current)
  }
  for (const unit of setup.units ?? []) use(unit.ref, 'setup.units')
  for (const marker of setup.markers ?? []) use(marker.ref, 'setup.markers')
  for (const air of setup.air ?? []) use(air.ref, 'setup.air')
  for (const [pool, entries] of Object.entries(setup.pools ?? {})) {
    for (const entry of entries) if (typeof entry.ref === 'string') use(entry.ref, `setup.pools.${pool}`)
  }
  for (const entry of setup.dead_pile ?? []) use(entry.ref, 'setup.dead_pile')
  for (const group of reinforcements) for (const entry of group.entries ?? []) use(entry.ref, `reinforcements.turn${group.turn}`)
  return refs
}

test('manifest 列出 02–07 六剧本与指纹', async () => {
  const manifest = await readJson('manifest.json')
  assert.equal(manifest.schema, 'ttw-scenario-data-pack-v1')
  assert.deepEqual(manifest.scenarioIds, Object.keys(expected))
  assert.equal(manifest.scenarios.length, 6)
  for (const [index, scenarioId] of Object.keys(expected).entries()) {
    const entry = manifest.scenarios[index]
    const want = expected[scenarioId]
    assert.equal(entry.scenarioId, scenarioId)
    assert.equal(entry.number, want.number)
    assert.equal(entry.turns, want.turns)
    assert.deepEqual(entry.panels, want.panels)
    assert.deepEqual(entry.sides, ['axis', 'soviet'])
    assert.equal(typeof entry.firstPlayer, 'string')
    assert.equal(typeof entry.setupOrder, 'string')
    assert.match(entry.fingerprint, /^sha256:[0-9a-f]{16}$/)
    for (const key of fileOrder) assert.equal(typeof entry.files[key], 'string', `${scenarioId} 缺 ${key} 文件`)
  }
})

test('初设、增援、胜利条件与 manifest 计数一致', async () => {
  const manifest = await readJson('manifest.json')
  for (const entry of manifest.scenarios) {
    const setup = await readJson(entry.files.setup)
    const reinforcements = await readJson(entry.files.reinforcements)
    const objectives = await readJson(entry.files.objectives)
    assert.equal(setup.meta.id, entry.number, `${entry.scenarioId} 初设剧本号`)
    assert.equal(setup.meta.turns, entry.turns, `${entry.scenarioId} 初设回合数`)
    assert.equal(setup.meta.first_turn, entry.firstTurn)
    assert.equal(setup.meta.last_turn, entry.lastTurn)
    assert.equal(setup.meta.first_player, entry.firstPlayer)
    assert.equal(setup.meta.setup_order, entry.setupOrder)
    assert.equal(setup.units.length, entry.counts.setupUnits)
    assert.equal(setup.markers.length, entry.counts.setupMarkers)
    assert.equal(setup.air.length, entry.counts.setupAir)
    assert.equal(Object.keys(setup.pools ?? {}).length, entry.counts.setupPools)
    assert.equal((setup.dead_pile ?? []).length, entry.counts.setupDeadPile)
    assert.equal((setup.random_draws ?? []).length, entry.counts.setupRandomDraws)
    assert.equal(reinforcements.length, entry.counts.reinforcementGroups)
    assert.equal(reinforcements.reduce((sum, group) => sum + (group.entries ?? []).length, 0), entry.counts.reinforcementEntries)
    assert.equal(objectives.scenario, String(entry.number).padStart(2, '0'))
    assert.equal(objectives.terminal.turn, entry.turns)
    assert.equal(typeof objectives.type, 'string')
    assert.ok(objectives.vp && objectives.terminal)
    assert.ok(Array.isArray(objectives.vpSources))
    for (const group of reinforcements) {
      assert.equal(typeof group.turn, 'number')
      assert.ok(['axis', 'soviet'].includes(group.side))
      assert.ok(Array.isArray(group.entries))
      if (group.entries.length === 0) {
        assert.ok(Array.isArray(group.replacements) && group.replacements.length > 0, `${entry.scenarioId} 第 ${group.turn} 回合空增援组既无 entries 也无 replacements`)
      }
    }
  }
})

test('地形切片覆盖剧本地图与全部落位格', async () => {
  const manifest = await readJson('manifest.json')
  for (const entry of manifest.scenarios) {
    const setup = await readJson(entry.files.setup)
    const terrain = await readJson(entry.files.terrain)
    assert.equal(terrain.schema, 'ttw-scenario-terrain-v1')
    assert.equal(terrain.scenarioId, entry.scenarioId)
    assert.deepEqual(terrain.panels, entry.panels)
    assert.equal(terrain.slices.length, entry.panels.length)
    const hexSets = new Map()
    let hexes = 0
    let featureEdges = 0
    for (const sliceRef of terrain.slices) {
      assert.ok(entry.panels.includes(sliceRef.panel))
      const raw = await readText(new URL(sliceRef.path, new URL(entry.files.terrain, packRoot)))
      const slice = JSON.parse(raw)
      assert.equal(slice.schema, 'ttw-map-slice-v1')
      assert.equal(slice.panel, sliceRef.panel)
      assert.equal(slice.hexes.length, sliceRef.hexes)
      assert.equal(slice.counts.hexes, slice.hexes.length)
      assert.equal(slice.counts.edges, slice.counts.featureEdges + slice.counts.openEdges)
      assert.equal(slice.counts.featureEdges, slice.edges.length)
      assert.equal(slice.counts.featureEdges, sliceRef.featureEdges)
      assert.ok(slice.edges.every((edge) => edge.dir_a !== undefined), `${sliceRef.panel} 缺 dir_a`)
      assert.ok(slice.hexes.some((hex) => Array.isArray(hex.cut_edges) && hex.cut_edges.length > 0), `${sliceRef.panel} 缺 cut_edges`)
      assert.ok(terrain.gaps.every((gap) => !gap.includes('deferred_fields')), '缺口文案仍引用不存在的 deferred_fields')
      assert.ok(terrain.gaps.some((gap) => gap.includes('items.supply_source') && gap.includes('null')), '补给源缺口未写实际状态')
      assert.equal(fingerprint(raw), sliceRef.fingerprint)
      hexSets.set(sliceRef.panel, new Set(slice.hexes.map((hex) => hex.hex_id)))
      hexes += slice.hexes.length
      featureEdges += slice.edges.length
    }
    assert.equal(terrain.counts.hexes, hexes)
    assert.equal(terrain.counts.featureEdges, featureEdges)
    assert.equal(entry.counts.terrainHexes, hexes)
    assert.equal(entry.counts.terrainFeatureEdges, featureEdges)
    for (const collection of ['units', 'markers']) {
      for (const piece of setup[collection] ?? []) {
        if (!piece.at) continue
        const set = hexSets.get(piece.at.map)
        assert.ok(set, `${entry.scenarioId} ${piece.ref} 使用未纳入的地图 ${piece.at.map}`)
        assert.ok(set.has(hexId(piece.at)), `${entry.scenarioId} ${piece.ref} 落位格 ${hexId(piece.at)} 不在切片内`)
      }
    }
  }
})

test('编成 OOB 对每个 ref 有解析结果或缺口登记', async () => {
  const manifest = await readJson('manifest.json')
  for (const entry of manifest.scenarios) {
    const setup = await readJson(entry.files.setup)
    const reinforcements = await readJson(entry.files.reinforcements)
    const oob = await readJson(entry.files.oob)
    assert.equal(oob.schema, 'ttw-scenario-oob-v1')
    assert.equal(oob.scenarioId, entry.scenarioId)
    const refs = setupRefs(setup, reinforcements)
    assert.equal(Object.keys(oob.refs).length, refs.size)
    let resolved = 0
    let unresolved = 0
    for (const [ref, usage] of refs) {
      const record = oob.refs[ref]
      assert.ok(record, `${entry.scenarioId} 缺少 ref ${ref}`)
      assert.equal(record.uses, usage.uses, `${entry.scenarioId} ${ref} 使用次数`)
      assert.deepEqual([...record.sources].sort(), [...usage.sources].sort())
      if (record.definitionId === null) {
        unresolved += 1
        assert.equal(typeof record.reason, 'string')
      } else {
        resolved += 1
        const definition = oob.definitions[record.definitionId]
        assert.ok(definition, `${entry.scenarioId} ${ref} 指向不存在的定义 ${record.definitionId}`)
        assert.equal(definition.name, ref)
        assert.equal(typeof definition.combat_category, 'string')
      }
    }
    assert.equal(entry.counts.oobDefinitions, Object.keys(oob.definitions).length)
    assert.equal(entry.counts.oobResolvedRefs, resolved)
    assert.equal(entry.counts.oobUnresolvedRefs, unresolved)
    assert.equal(oob.counts.refs, refs.size)
    assert.equal(oob.counts.resolvedRefs, resolved)
    assert.equal(oob.counts.unresolvedRefs, unresolved)
    assert.equal(oob.counts.formations, oob.formations.length)
    for (const formation of oob.formations) {
      assert.equal(typeof formation.id, 'string')
      assert.ok(Array.isArray(formation.members))
    }
    assert.ok(Array.isArray(entry.gaps))
    if (unresolved > 0) assert.ok(entry.gaps.some((gap) => gap.includes('未在算子库找到定义')))
  }
})

test('manifest 指纹可由包内文件复算', async () => {
  const manifest = await readJson('manifest.json')
  for (const entry of manifest.scenarios) {
    const contents = {}
    for (const key of fileOrder) contents[key] = await readText(entry.files[key])
    assert.equal(scenarioFingerprint(contents), entry.fingerprint, `${entry.scenarioId} 指纹不一致`)
  }
  const mapFingerprints = {}
  for (const map of manifest.maps) {
    const raw = await readText(map.path)
    mapFingerprints[map.panel] = fingerprint(raw)
    assert.equal(mapFingerprints[map.panel], map.fingerprint, `${map.panel} 地图指纹不一致`)
  }
  assert.equal(packFingerprint(manifest, mapFingerprints), manifest.packFingerprint)
})
