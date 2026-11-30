import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { after, before, test } from 'node:test'
import { sourceCitySites, sourceDnieperEdges } from './support-map-source.mjs'

const GAME = dirname(dirname(fileURLToPath(import.meta.url)))
const GENERATOR = join(GAME, 'scripts', 'godot-dnieper-opening-data.mjs')
const ROOT = 'D:/war game/OCS各作数据库/OCS第三个冬天'
const read = async (...parts) => JSON.parse((await readFile(join(ROOT, ...parts), 'utf8')).replace(/^\uFEFF/, ''))

let scratch = ''
let bundle = null

before(async () => {
  scratch = await mkdtemp(join(tmpdir(), 'ttw-01-event-data-'))
  const output = join(scratch, '01-opening-data.json')
  execFileSync(process.execPath, ['--experimental-strip-types', GENERATOR, ROOT, output], {
    cwd: GAME, stdio: 'pipe', timeout: 240000,
  })
  bundle = JSON.parse(await readFile(output, 'utf8'))
})

after(async () => {
  if (scratch) await rm(scratch, { recursive: true, force: true })
})

test('01 map graph carries printed city names instead of empty strings', async () => {
  const cities = bundle.view.mapGraph.cities
  const sourceCities = sourceCitySites(await read('地图数据库', 'map_hexes.json'))
  // 源库会持续人工修正，不锁 210/211；锁的是生成器与源库两侧独立算出的聚落格一致。
  assert.equal(Object.keys(cities).length, sourceCities.size,
    '城市点数：数据包与源库独立计算一致')
  assert.deepEqual(new Set(Object.keys(cities)), new Set(sourceCities.keys()),
    '城市格集合：数据包与源库一致')
  assert.equal(cities['A1.30'].name, 'Lvov')
  assert.equal(cities['B4.24'].name, 'Kiev')
  assert.equal(cities['C55.4'].name, 'Odessa')
  for (const [hex, city] of Object.entries(cities)) {
    const source = sourceCities.get(hex)
    assert.ok(source, `${hex} 在源库中应为聚落格`)
    assert.equal(typeof city.name, 'string', `${hex} city name is a string`)
    assert.notEqual(city.name, '', `${hex} city name is printed`)
    assert.ok(source.names.has(city.name), `${hex} 城市名取自源库印刷名`)
    assert.ok(typeof city.level === 'string' && city.level !== '', `${hex} city level`)
  }
})

test('01 map graph keeps the printed Dnieper identity and the C-24/25 upstream limit', async () => {
  const edges = bundle.view.mapGraph.edges
  const named = Object.entries(edges).filter(([, edge]) => edge.riverName === 'dnieper')
  const sourceHexes = await read('地图数据库', 'map_hexes.json')
  const sourceEdges = await read('地图数据库', 'map_edges.json')
  const sourceDnieper = sourceDnieperEdges(sourceHexes, sourceEdges)
  // 源库会持续人工修正，测试锁的是数据包与源库去重后的第聂伯河格边一致，不是固定 150/155。
  assert.deepEqual(new Set(named.map(([key]) => key)), sourceDnieper,
    'Dnieper 格边集合：数据包与源库去重后一致')
  assert.equal(named.length, sourceDnieper.size,
    `Dnieper 格边数：数据包与源库一致（${named.length}/${sourceDnieper.size}）`)
  // 专规 1.4 只划分河段；C-24/25 只给上游极限格 D43.24/D43.25 和河口格清单，
  // 没有条款需要逐边上下游排序，因此数据包不应生成流向字段。
  for (const [key, edge] of named) {
    assert.equal(edge.riverDownstreamHex, undefined, `${key} 不应生成专规未要求的流向`)
    assert.equal(edge.riverFlowBasis, undefined, `${key} 不应生成专规未要求的流向依据`)
  }
  assert.deepEqual(bundle.campaign.dnieperRules, {
    majorFrom: 'D31.34',
    volgaBetween: ['D32.33', 'D11.02'],
    patrolUpstreamLimit: ['D43.24', 'D43.25'],
    patrolEstuaryHexes: ['D7.05', 'D2.05', 'C60.05', 'C56.05'],
  }, '专规 1.4 段端点与 C-24/25 上游极限按原文挂作品层')
  const sourceHex = (id) => sourceHexes.items.find((hex) => hex.hex_id === id)
  // 印刷行号越大越靠北；沿河往南 = 行号更小，C-24/25 以 D43.24/D43.25 为最上游端点。
  assert.ok(sourceHex('D31.34').row > sourceHex('D43.24').row &&
    sourceHex('D43.24').row > sourceHex('D11.02').row, 'row order D31.34 > D43.24 > D11.02')
  assert.ok(sourceHex('D31.34').center_px[1] < sourceHex('D43.24').center_px[1] &&
    sourceHex('D43.24').center_px[1] < sourceHex('D11.02').center_px[1], 'center_y increases southward')
  assert.equal(edges['D43.24|D43.25'].riverName, 'dnieper',
    'Dnepropetrovsk is the event C-24/25 upstream anchor')
  assert.ok(bundle.campaign.gaps.some((gap) => gap.code === 'dnestr-river-identity'),
    'Dnestr identity has no map-database source and is registered as a gap')
})

test('01 catalog contains the two unreferenced event units', () => {
  const definitions = Object.values(bundle.view.catalog.definitions)
  const b25 = definitions.find((definition) => definition.name === 'Sov B-25')
  const mountain = definitions.find((definition) => definition.name === 'Ge 1 Mtn Div')
  assert.ok(b25, 'B-25 definition for event C-35')
  assert.equal(b25.kind, 'aircraft')
  assert.ok(mountain, '1st Mountain Division definition for event R-15')
  assert.equal(mountain.kind, 'land')
  assert.equal(mountain.re, 3)
})

test('01 campaign state exposes the 1.9 event table and one-time markers', () => {
  const events = bundle.campaign.events
  assert.equal(events.table.common.length, 27)
  assert.equal(events.table.rare.length, 19)
  assert.equal(events.table.common.length + events.table.rare.length, 46)
  assert.deepEqual(events.table.firstDie, { 1: 'common', 2: 'common', 3: 'common', 4: 'common', 5: 'rare', 6: 'no-event' })
  assert.deepEqual(events.onceUsed, {})
  const onceIds = [...events.table.common, ...events.table.rare].filter((event) => event.once).map((event) => event.id)
  assert.deepEqual(onceIds.sort(), ['C-12-13', 'C-14', 'C-23', 'C-41-42', 'R-15', 'R-16-21', 'R-26', 'R-35-36', 'R-41-42', 'R-53-54'].sort())
  assert.equal(events.table.common.find((event) => event.id === 'C-35').maxUses, 2)
  const rareCodes = events.table.rare.flatMap((event) => event.codes)
  const expectedRareCodes = []
  for (const [from, to] of [[11, 26], [31, 36], [41, 46], [51, 56], [61, 66]]) {
    for (let code = from; code <= to; code++) expectedRareCodes.push(code)
  }
  assert.deepEqual(rareCodes, expectedRareCodes)
})

test('01 campaign state exposes front posture, 3.3e limits and barrage track', () => {
  const campaign = bundle.campaign
  assert.equal(campaign.fronts.length, 4)
  const byFront = Object.fromEntries(campaign.fronts.map((front) => [front.front, front]))
  assert.equal(byFront[1].posture, 'offensive')
  assert.equal(byFront[2].posture, 'offensive')
  assert.equal(byFront[3].posture, 'regrouping')
  assert.equal(byFront[4].posture, 'regrouping')
  assert.equal(byFront[1].turnsInPosture, 3)
  assert.equal(byFront[3].turnsInPosture, 3)
  assert.equal(byFront[4].turnsInPosture, 2)
  for (const front of campaign.fronts) {
    assert.equal(front.minTurnsInPosture, 3)
    assert.equal(front.maxOffensiveTurns, 9)
    assert.ok(bundle.opening.units[front.hqId], 'front HQ instance exists')
    assert.ok(bundle.view.catalog.definitions[bundle.opening.units[front.hqId].definition], 'front HQ definition exists')
  }
  assert.equal(campaign.barrageMarkers.length, 4)
  assert.equal(campaign.barrageMarkers.filter((marker) => marker.state === 'ready').length, 2)
  assert.deepEqual(campaign.barrageMarkers.filter((marker) => marker.state === 'track').map((marker) => marker.trackSlot), [2, 2])
  assert.equal(campaign.initiative.firstTurn.first, 'soviet')
})

test('01 campaign state carries reserve/trainbusting/pools/dead pile/VP/mud', () => {
  const campaign = bundle.campaign
  assert.equal(campaign.reserveMarkers.filter((marker) => marker.side === 'soviet').length, 10)
  assert.equal(campaign.reserveMarkers.filter((marker) => marker.side === 'axis').length, 8)
  assert.equal(campaign.trainbusting.length, 0)
  for (const side of ['axis', 'soviet']) {
    assert.deepEqual(campaign.replacementPools[side], { pax: 0, allyPax: 0, eq4: 0, eq5: 0, air: 0, special: 0 })
  }
  assert.equal(campaign.deadPile.length, 46)
  for (const entry of campaign.deadPile) {
    assert.ok(entry.definition, `${entry.ref} resolves to a definition`)
    assert.ok(bundle.view.catalog.definitions[entry.definition], `${entry.ref} definition is exported`)
    assert.ok(['land', 'aircraft'].includes(entry.kind), `${entry.ref} kind`)
  }
  assert.equal(campaign.vp.start, 0)
  assert.equal(campaign.vp.score, 0)
  assert.deepEqual(campaign.vp.ledger, [])
  assert.equal(campaign.vp.sources.length, 14)
  assert.equal(campaign.vp.terminal.turn, 63)
  assert.deepEqual(campaign.vp.terminal.suddenDeath, { axisAtOrBelow: -2, sovietAtOrAbove: 16 })
  assert.equal(campaign.weather.ground, 'dry')
  assert.equal(campaign.weather.mudStreak, 0)
  assert.equal(campaign.weather.mudStreakMonth, null)
  assert.deepEqual(campaign.weather.april.turns, [56, 57, 58, 59, 60, 61, 62, 63])
  assert.deepEqual(campaign.weather.april.dryFaces, [1, 2])
  assert.deepEqual(campaign.weather.april.mudFaces, [3, 4, 5, 6])
  assert.equal(campaign.weather.april.endOnStreak, 3)
})
