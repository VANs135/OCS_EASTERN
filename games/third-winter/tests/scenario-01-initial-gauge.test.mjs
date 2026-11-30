import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { after, before, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import { edgeKey } from '@ocs-eastern/series/ground-map'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { prepareCampaignSetup } from '../src/import/campaign-setup.ts'
import { campaignTerrain } from '../src/import/campaign-terrain.ts'
import { loadThirdWinterV2Units } from '../src/import/unit-v2.ts'
import { campaignMapInPlayArea, ttwCampaignPlayArea } from '../src/ttw/campaign/play-area-files.mjs'
import { prepareDnieperBoard } from '../src/match/dnieper-opening.ts'
import { dnieperControlSites } from '../src/match/dnieper-initial-control.ts'
import { dnieperInitialRailGauge, dnieperRailNetwork } from '../src/match/dnieper-initial-gauge.ts'
import { sourceCitySites } from './support-map-source.mjs'

const ROOT = 'D:/war game/OCS各作数据库/OCS第三个冬天'
const SCENARIO = '01-dnepr-battles'
const read = async (...parts) => JSON.parse((await readFile(join(ROOT, ...parts), 'utf8')).replace(/^\uFEFF/, ''))
const GAME = dirname(dirname(fileURLToPath(import.meta.url)))
const GENERATOR = join(GAME, 'scripts', 'godot-dnieper-opening-data.mjs')

let scratch = ''
let bundle = null

before(async () => {
  scratch = await mkdtemp(join(tmpdir(), 'ttw-01-gauge-'))
  const output = join(scratch, '01-opening-data.json')
  execFileSync(process.execPath, ['--experimental-strip-types', GENERATOR, ROOT, output], {
    cwd: GAME, stdio: 'pipe', timeout: 240000,
  })
  bundle = JSON.parse(await readFile(output, 'utf8'))
})

after(async () => {
  if (scratch) await rm(scratch, { recursive: true, force: true })
})

async function load() {
  const [hexes, edges, catalog, setupRaw] = await Promise.all([
    read('地图数据库', 'map_hexes.json'), read('地图数据库', 'map_edges.json'),
    loadThirdWinterV2Units((file) => read('data', file)), read('scenarios', SCENARIO, 'setup.json'),
  ])
  const map = indexTtwCampaignMap(hexes, edges)
  const playable = campaignMapInPlayArea(map, ttwCampaignPlayArea(SCENARIO))
  const terrain = campaignTerrain(playable)
  const setup = prepareCampaignSetup(setupRaw, catalog.aliases, map, playable)
  return { catalog, setup, setupRaw, map, playable, terrain, hexes }
}

test('scenario 01 initial gauge traces Soviet east/north rail edge entries, including the B43.20 branch', async () => {
  const loaded = await load()
  const gauges = dnieperInitialRailGauge({ map: loaded.playable, railAt: loaded.terrain.railAt })
  const packGauges = bundle.view.mapGraph.railGauge
  // 源库会持续人工修正，不锁 286/1545；锁的是数据包 railGauge 与源库轨距追踪两侧一致。
  assert.deepEqual(Object.keys(gauges).sort(), Object.keys(packGauges).sort(),
    '铁路边集合：数据包与源库一致')
  for (const [edge, gauge] of Object.entries(gauges)) {
    assert.equal(packGauges[edge], gauge, `${edge} 轨距：数据包不得偏离源库追踪`)
  }
  const broadEdges = (gaugeMap) => Object.values(gaugeMap).filter((gauge) => gauge === 'broad').length
  assert.equal(broadEdges(packGauges), broadEdges(gauges), '宽轨边数：数据包与源库独立计算一致')
  assert.equal(gauges[edgeKey('B43.20', 'B44.19')], 'broad',
    'RVGK-2 start lies on the northern-edge Soviet rail line, not a standard-gauge spur')
  assert.equal(gauges[edgeKey('B32.18', 'B32.19')], 'broad')
  assert.equal(gauges[edgeKey('B33.18', 'B32.18')], 'broad', 'east through B48.16 is converted')
  assert.equal(gauges[edgeKey('B32.18', 'B32.17')], 'standard', 'south towards B31.13 is not converted')
  assert.equal(gauges[edgeKey('B16.28', 'B17.29')], 'broad', 'B16.28 east line')
  assert.equal(gauges[edgeKey('B16.27', 'B16.28')], 'standard')
  assert.equal(gauges[edgeKey('B46.3', 'B47.4')], 'broad')
  assert.equal(gauges[edgeKey('B45.4', 'B46.3')], 'standard')
  assert.equal(gauges[edgeKey('D55.8', 'D55.9')], 'broad')
})

test('scenario 01 railheads are the only broad-gauge junctions and B16.35 has no on-map edge', async () => {
  const loaded = await load()
  const railheads = ['D55.5', 'D55.9', 'D51.21', 'D55.26', 'B46.3', 'B32.18', 'B16.28', 'B16.35']
    .map((hex) => ({ side: 'soviet', hex }))
  const network = dnieperRailNetwork({ map: loaded.playable, railAt: loaded.terrain.railAt }, railheads)

  assert.deepEqual(network.initialGaugeJunctions, railheads.map(({ hex }) => hex))
  assert.equal(network.edge('B16.28', 'B17.29')?.gauge, 'broad')
  assert.equal(network.edge('B16.35', 'B15.35')?.gauge ?? 'standard', 'standard')
  // 书明 Railhead 是苏军端头：图内可查的端头必须一侧苏军宽轨、另一侧德军标准轨。
  for (const hex of railheads.map(({ hex }) => hex).filter((hex) => hex !== 'B16.35')) {
    const gauges = loaded.playable.neighbors(hex)
      .map((next) => network.edge(hex, next)?.gauge)
      .filter(Boolean)
    assert.ok(gauges.includes('broad'), `${hex} has a Soviet broad-gauge side`)
    assert.ok(gauges.includes('standard'), `${hex} has a German standard-gauge side`)
  }
})

test('scenario 01 opening control covers settlements/VP sites, not railhead-only points or ordinary rail hexes', async () => {
  const loaded = await load()
  const opening = prepareDnieperBoard(loaded)
  const sites = dnieperControlSites({ citySites: loaded.map.cities })
  const sourceSites = sourceCitySites(loaded.hexes)
  // 同上：控制点数量由源库聚落格独立算出，不锁 210。
  assert.equal(sites.size, sourceSites.size, '开局控制点数：索引与源库聚落格一致')
  assert.deepEqual(new Set(Object.keys(opening.hexControl ?? {})), sites)
  assert.equal(opening.hexControl?.['D55.5'], 'soviet',
    'D55.5 is a Village settlement; its control comes from the settlement, not the railhead marker')
  assert.equal(opening.hexControl?.['D51.21'], undefined, 'a railhead in the open is not control')
  assert.equal(opening.hexControl?.['B32.18'], undefined, 'a railhead in the open is not control')
  assert.equal(opening.hexControl?.['B16.28'], undefined, 'a railhead in the woods is not control')
  assert.equal(opening.hexControl?.['B41.6'], 'axis', 'Poltava starts Axis-held')
  for (const hex of ['B3.24', 'C55.4', 'C55.5', 'C56.4', 'A58.1', 'A41.12', 'A42.11', 'A14.22']) {
    assert.ok(opening.hexControl?.[hex], `${hex} is a victory-point city hex and must carry opening control`)
  }
  assert.equal(opening.hexControl?.['D54.5'], undefined, 'a plain rail hex has no control record')
})

test('TTW S01 Wrong Gauge lines stay standard while their other rail directions remain broad', async () => {
  const loaded = await load()
  const network = dnieperRailNetwork({ map: loaded.playable, railAt: loaded.terrain.railAt }, [])
  // TTW S01 p.1 Wrong Gauge Markers, paired markers define the intervening line.
  const germanLines = [
    ['D57.1', 'D56.1', 'D55.2', 'D55.3', 'D55.4', 'D56.4'],
    ['B20.30', 'B20.31', 'B20.32', 'B20.33', 'B19.34', 'B19.35', 'B18.35'],
    ['B54.9', 'B53.10', 'B52.9', 'B51.10', 'B50.9', 'B49.9', 'B48.8',
      'B47.8', 'B46.7', 'B45.7', 'B44.6', 'B43.7', 'B42.6'],
    ['D50.35', 'B49.1', 'B48.0', 'B47.0', 'D47.33', 'D48.32', 'D48.31',
      'D48.30', 'D48.29', 'D48.28', 'D47.28', 'D47.27', 'D46.26', 'D46.25', 'D45.25'],
  ]
  for (const line of germanLines) for (let index = 1; index < line.length; index++) {
    const [a, b] = [line[index - 1], line[index]]
    assert.equal(network.edge(a, b)?.gauge, 'standard', a + ' to ' + b)
    assert.equal(network.edge(b, a)?.gauge, 'standard', b + ' to ' + a)
  }
  // The original D50.35 marker is the canonical B50.1 seam hex.
  assert.equal(loaded.playable.resolveHex('D50.35'), 'B50.1')
  assert.equal(network.edge('D50.35', 'B49.1')?.gauge, 'standard')
  assert.equal(network.edge('B50.01', 'B49.01')?.gauge, 'standard')
  assert.equal(network.edge('D50.35', 'B51.2')?.gauge, 'broad',
    'the southwest restriction must leave the northeast Soviet line usable')
  assert.equal(network.edge('B54.09', 'B55.10')?.gauge, 'broad',
    'the western German line must leave the eastern Soviet line usable')
  assert.equal(network.edge('B20.30', 'B20.29')?.gauge, 'broad')
  assert.equal(network.edge('B20.28', 'B20.27')?.gauge, 'standard')
  const betweenRailheads = ['D55.5', 'D56.5', 'D56.6', 'D56.7', 'D55.8', 'D55.9']
  for (let index = 1; index < betweenRailheads.length; index++) {
    assert.equal(network.edge(betweenRailheads[index - 1], betweenRailheads[index])?.gauge, 'broad')
  }
})

test('TTW S01 refuses a changed map when a printed Wrong Gauge line loses a rail edge', async () => {
  const loaded = await load()
  const railAt = (a, b) => edgeKey(a, b) === edgeKey('B50.1', 'B49.1')
    ? undefined : loaded.terrain.railAt(a, b)
  assert.throws(() => dnieperInitialRailGauge({ map: loaded.playable, railAt }),
    /German railway is missing: B50.1 to B49.1/)
})
