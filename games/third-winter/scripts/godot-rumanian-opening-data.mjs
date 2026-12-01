import { mkdir, open, readFile, writeFile } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { campaignHexKey, tryCampaignHexKey } from '../src/import/hex-id.ts'
import { prepareCampaignSetup } from '../src/import/campaign-setup.ts'
import { prepareCampaignReinforcements } from '../src/import/campaign-reinforcements.ts'
import { campaignTerrain } from '../src/import/campaign-terrain.ts'
import { scorpionGroundProfile } from '../src/import/ground-profile.ts'
import { scorpionCombatSymbols } from '../src/import/scorpion-combat-symbols.ts'
import { scorpionArtillery } from '../src/import/scorpion-artillery.ts'
import { loadThirdWinterV2Units } from '../src/import/unit-v2.ts'
import { campaignMapInPlayArea } from '../src/ttw/campaign/play-area.ts'
import { dnieperInitialRailGauge } from '../src/match/dnieper-initial-gauge.ts'
import { dnieperCampaignBoards } from '../src/match/dnieper-campaign-boards.ts'
import { dnieperGroundMovementBoard } from '../src/match/dnieper-ground-movement.ts'
import { campaignArrivalCandidates } from '../src/ttw/campaign/arrival-sites.ts'
import { buildDnieperCampaignState } from '../src/import/ttw-dnieper-campaign.ts'
import { rebuildProfile } from './dnieper-rebuild-table.mjs'

// 剧本 06「罗马尼亚终局」：6 回合、仅 C 图、轴心先手、苏军先设置、地图外两个 3 级空军基地。
// 剧本 06「罗马尼亚终局」：6 回合、仅 C 图、轴心先手、苏军先设置、地图外两个 3 级空军基地。
// 本导出器只产出原生战役引擎需要的数据切片；数值一律取 TS 权威层与剧本数据包，
// 专规未写的字段不补。06 与 01–05 共用战役图与战役回合引擎。
const SCENARIO = '06-rumanian-finish'
const dist = fileURLToPath(new URL('../../../dist/', import.meta.url))
const [root, output = join(dist, 'godot', '06-opening-data.json')] = process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录，可另传输出路径')

const repo = fileURLToPath(new URL('..', import.meta.url))
const packRoot = join(repo, 'data', 'scenario-pack', SCENARIO)
const readJson = async (path) => JSON.parse((await readFile(path, 'utf8')).replace(/^\uFEFF/, ''))
const projectMapRoot = fileURLToPath(new URL('../godot/data/map/', import.meta.url))
const read = async (...parts) => parts[0] === '地图数据库'
  ? readJson(join(projectMapRoot, ...parts))
  : readJson(join(resolve(root), ...parts))
const readPack = async (name) => readJson(join(packRoot, name))

async function pngSize(path) {
  const handle = await open(path, 'r')
  try {
    const head = Buffer.alloc(24)
    await handle.read(head, 0, 24, 0)
    if (head.toString('ascii', 1, 4) !== 'PNG') throw new Error(`不是 PNG：${path}`)
    return { width: head.readUInt32BE(16), height: head.readUInt32BE(20) }
  } finally {
    await handle.close()
  }
}

function campaignPitch(items) {
  const columns = new Map()
  for (const hex of items) {
    if (hex.on_map === false || !Array.isArray(hex.center_px)) continue
    const key = `${hex.panel}:${hex.col}`
    if (!columns.has(key)) columns.set(key, [])
    columns.get(key).push(hex)
  }
  const gaps = []
  for (const rows of columns.values()) {
    rows.sort((left, right) => left.row - right.row)
    for (let index = 1; index < rows.length; index++) gaps.push(Math.abs(rows[index].center_px[1] - rows[index - 1].center_px[1]))
  }
  gaps.sort((left, right) => left - right)
  const median = gaps[Math.floor(gaps.length / 2)]
  if (!Number.isFinite(median) || median <= 0) throw new Error('无法从 map_hexes.json 推出战役格距')
  return median
}

const [hexes, edges, catalog, setupRaw, reinforcementsRaw, objectivesRaw] = await Promise.all([
  read('地图数据库', 'map_hexes.json'), read('地图数据库', 'map_edges.json'),
  loadThirdWinterV2Units((file) => read('data', file)), readPack('setup.json'),
  readPack('reinforcements.json'), readPack('objectives.json'),
])
const geometry = indexTtwCampaignMap(hexes, edges)
// 06 只用 C 图；可玩区域以作品层声明为准，导出器不回读 TS 的剧本登记表。
const declaration = await readJson(join(repo, 'scenarios', SCENARIO, 'scenario.json'))
const declaredArea = declaration.playArea
if (!declaredArea) throw new Error(`剧本 06 的 play-area 未登记：${SCENARIO}`)
const panelSet = new Set(declaredArea.kind === 'panels' ? declaredArea.panels
  : declaredArea.kind === 'panel-window' ? [declaredArea.panel] : [])
const playable = panelSet.size
  ? campaignMapInPlayArea(geometry, { kind: 'hex-list',
    hexes: [...geometry.onMapHexes].filter((hex) => panelSet.has(hex.charAt(0))).sort() })
  : campaignMapInPlayArea(geometry, declaredArea)
if (!playable) throw new Error('剧本 06 的可玩区域为空')
const setup = prepareCampaignSetup(setupRaw, catalog.aliases, geometry, playable)
const reinforcement = prepareCampaignReinforcements(reinforcementsRaw, catalog.aliases, geometry, playable)

const KIND_LABELS = new Set(['land', 'hq', 'transport', 'air-army-hq', 'luftflotte-hq'])
const GARRISON = { combat: false, mobility: 'leg', allowance: 0, printedRe: 0, actionRating: 0,
  attackCapable: false, strength: 0, combatClass: 'other', antiTank: 0, printedSteps: 1, currentRe: 0 }
const gaps = []

const hexIds = [...playable.availableHexes].sort()
const printedHex = (at) => `${at.map}${at.col}.${String(at.row).padStart(2, '0')}`
const resolvePrinted = (raw) => {
  const key = tryCampaignHexKey(raw)
  return key && playable.availableHexes.has(key) ? key : null
}

function groundUnit(counter) {
  const definition = catalog.definitions.get(counter.definition)
  const kind = counter.kind ?? definition?.kind
  const hex = counter.hex
  if (!definition || !hex) throw new Error(`剧本 06 算子缺少定义或格号：${counter.id}`)
  const source = definition.source
  if (kind === 'air-army-hq' || kind === 'luftflotte-hq') {
    return { side: counter.side, ...GARRISON, definition: counter.definition, hex,
      stepsLost: counter.stepsLost ?? 0, fueled: false, kind }
  }
  const combatProfile = scorpionGroundProfile(definition, 'combat')
  const moveProfile = scorpionGroundProfile(definition, 'move')
  const staticGround = !combatProfile && !moveProfile
  const profile = combatProfile ?? moveProfile ?? { side: source.side, combat: false, mobility: 'leg', allowance: 0 }
  const stats = source.faces.combat?.stats
  const headquarters = kind === 'hq'
  const kessel = source.abilities?.includes('kessel_supply') === true
  const artillery = scorpionArtillery(definition, 'combat')
  const throwRange = stats?.dropRange
  const attackCapable = profile.combat && !headquarters && typeof stats?.attack === 'number' && stats.attack > 0 &&
    stats.defensiveOnly !== true && !artillery
  const strength = staticGround ? 0 : headquarters ? (kessel ? 2 : 5) : artillery ? 1
    : typeof stats?.attack === 'number' ? stats.attack : 0
  const rating = typeof stats?.artRange === 'number' ? stats.artRange : 0
  if (!Number.isInteger(rating) || rating < 0 || rating > 5) {
    throw new Error(`剧本 06 算子行动力不合法：${source.name} ${rating}`)
  }
  if (headquarters && throwRange !== null && throwRange !== undefined &&
      (typeof throwRange !== 'number' || !Number.isInteger(throwRange) || throwRange < 0)) {
    throw new Error(`剧本 06 指挥部投送范围不合法：${source.name}`)
  }
  const canThrow = headquarters && typeof throwRange === 'number'
  const printedRe = typeof source.re === 'number' ? source.re : 0
  const printedSteps = printedRe >= 1 ? printedRe : 1
  const currentRe = Math.max(0, printedRe - (counter.stepsLost ?? 0))
  return { ...profile, definition: counter.definition, hex, printedRe: source.re, actionRating: rating,
    attackCapable, strength, ...scorpionCombatSymbols(definition),
    formation: source.org?.parentFmt ?? undefined,
    hqKind: headquarters ? (source.hqKind ?? null) : undefined,
    abilities: source.abilities ?? [],
    headquarters: canThrow ? { throwRange, mobility: kessel ? 'leg' : 'truck', kessel } : undefined,
    traceDrawMobility: headquarters ? (kessel ? 'leg' : 'truck') : undefined,
    printedSteps, currentRe, stepsLost: counter.stepsLost ?? 0, fueled: false, kind }
}

const units = {}
const pieces = []
for (const counter of setup.counters) {
  const kind = counter.kind ?? catalog.definitions.get(counter.definition)?.kind
  if (kind === 'aircraft') {
    pieces.push({ id: counter.id, kind: 'aircraft', side: counter.side, definition: counter.definition,
      location: { kind: 'hex', hex: counter.hex }, stepsLost: counter.stepsLost ?? 0,
      reduced: (counter.stepsLost ?? 0) > 0, active: true })
    continue
  }
  if (!KIND_LABELS.has(kind)) {
    gaps.push({ code: 'setup-kind', note: `剧本 06 出现未归类初设算子：${counter.id} ${kind}` })
    continue
  }
  units[counter.id] = groundUnit(counter)
}

// 06 的 setup.air 未指定机场；“any air base”在原文是玩家自选，导出时保留为待放置池。
const airPool = []
for (const [index, entry] of (setupRaw.air ?? []).entries()) {
  const matches = catalog.aliases.get(entry.ref)
  if (matches?.length !== 1) {
    gaps.push({ code: 'air-definition', note: `06 飞机无法唯一解析：${entry.ref}` })
    continue
  }
  const definition = catalog.definitions.get(matches[0].key)
  const side = definition?.source?.side ?? (entry.ref.startsWith('Sov') ? 'soviet' : 'axis')
  const id = `air:06:${index + 1}`
  if (entry.entry === 'any_airbase') {
    airPool.push({ id, side, definition: matches[0].key, reduced: entry.reduced === true, note: entry.note ?? '' })
    continue
  }
  const hex = resolvePrinted(entry.entry)
  if (!hex) {
    gaps.push({ code: 'air-hex', note: `06 飞机落位格不在图内：${entry.ref} ${entry.entry}` })
    continue
  }
  pieces.push({ id, kind: 'aircraft', side, definition: matches[0].key, location: { kind: 'hex', hex },
    stepsLost: entry.reduced ? 1 : 0, reduced: entry.reduced === true, active: true })
}
if (airPool.length) {
  gaps.push({ code: 'air-any-base', note: `${airPool.length} 架剧本 06 飞机原文为 any air base，未指定格；导出为待放置池，不代玩家选机场` })
}

// 标记：只把引擎能消费的类别落到 opening；其余保留为 mapMarkers 并登记缺口。
const dumps = {}
const airBases = []
const hedgehogs = []
const railheads = []
const mapMarkers = []
const supplyTons = []
const transportMarkers = []
for (const marker of setupRaw.markers ?? []) {
  const ref = String(marker.ref ?? '')
  const side = String(marker.side ?? '')
  if (!marker.at) continue
  const hex = resolvePrinted(printedHex(marker.at))
  if (!hex) {
    gaps.push({ code: 'marker-hex', note: `06 标记落位格不在图内：${ref} ${printedHex(marker.at)}` })
    continue
  }
  const count = Number(marker.count ?? 1)
  if (ref === 'Supply Point') {
    const id = `supply:${side}:${hex}`
    dumps[id] = { side, tokens: Number(dumps[id]?.tokens ?? 0) + count, location: 'on-map', hex }
  } else if (ref === 'Airbase Strength 1' || ref === 'Airbase Strength 2' || ref === 'Airbase Strength 3') {
    airBases.push({ side, hex, level: Number(ref.slice(-1)) })
  } else if (ref === 'Hedgehog 1' || ref === 'Hedgehog 2' || ref === 'Hedgehog 3' || ref === 'Hedgehog 4') {
    hedgehogs.push({ side, hex, level: Number(ref.slice(-1)) })
  } else if (ref === 'Railhead') {
    railheads.push(hex)
    mapMarkers.push({ ref, side, hex, count })
  } else if (ref === 'Supply Ton 1T' || ref === 'Supply Ton 2T') {
    supplyTons.push({ ref, side, hex, count, tons: Number(ref.charAt(11)) })
  } else if (ref === 'Truck Points' || ref === 'Wagon Points') {
    transportMarkers.push({ ref, side, hex, count })
  } else if (ref === 'Sov Reserve' || ref === 'Axis Reserve') {
    // 预备标记是池数量，不落在具体格；由 campaign.reserveMarkers 记账。
  } else {
    mapMarkers.push({ ref, side, hex, count, note: marker.note ?? '' })
  }
}
if (supplyTons.length) gaps.push({ code: 'supply-ton-markers', note: `06 有 ${supplyTons.length} 条 Supply Ton 标记；原生只用 SP，吨位标记未折算` })
if (transportMarkers.length) gaps.push({ code: 'transport-markers', note: `06 有 ${transportMarkers.length} 条 Truck/Wagon 标记；原生运输点未接` })
for (const ref of new Set(mapMarkers.map((marker) => marker.ref))) {
  if (['Railhead'].includes(ref)) continue
  gaps.push({ code: 'map-marker', note: `06 标记 ${ref} 已保留在 opening.mapMarkers，盘面绘制/判定尚未接` })
}

const KIND_LABELS_AIR = new Set(['aircraft'])
for (const piece of pieces) if (!piece.definition) gaps.push({ code: 'air-definition', note: `06 飞机缺少定义：${piece.id}` })

const markerRefs = ['Airbase Strength 1', 'Airbase Strength 2', 'Airbase Strength 3',
  ...[1, 2, 3, 4, 5].map((points) => `Supply Point ${points}`),
  ...[1, 2].map((tons) => `Supply Ton ${tons}T`),
  ...[1, 2, 3].map((steps) => `Step Loss ${steps}`),
  'DG (Disorganized)', 'Axis Reserve', 'Sov Reserve', 'Out of Supply', 'Low/Exhausted', 'Exhausted',
  'misc_fueled.png', 'misc_fueled-Sv.png', 'Trainbusting - Axis', 'Trainbusting - Allied',
  ...[1, 2, 3, 4].map((level) => `Hedgehog ${level}`),
  'RVGK-1 Marker', 'RVGK-2 Marker', 'Railhead', 'Wrong Gauge', 'Pontoon Track Bridge',
  'Ge HQ 4 Pz Kessel', 'Ge Vorman KG', 'Ge Balck KG', 'Ge Hube KG', 'Ge Breith KG',
  'Bridge Status', 'Truck Points', 'Wagon Points', 'Supply Ton 1T', 'Supply Ton 2T']
const markers = Object.fromEntries(markerRefs.flatMap((ref) => {
  const matches = catalog.aliases.get(ref)
  if (matches?.length !== 1) return []
  const faces = matches[0].source.faces
  if (!faces.combat?.asset && !faces.move?.asset) return []
  return [[ref, { combat: faces.combat?.asset ?? null, move: faces.move?.asset ?? null }]]
}))

const referencedIds = [...new Set([...Object.values(units).map((unit) => unit.definition),
  ...pieces.map((piece) => piece.definition), ...airPool.map((piece) => piece.definition),
  ...reinforcement.entries.filter((order) => order.status === 'classified').map((order) => order.definition)])]
const EVENT_DEFINITION_NAMES = ['Sov B-25', 'Ge 1 Mtn Div']
for (const name of EVENT_DEFINITION_NAMES) {
  const matches = catalog.aliases.get(name)
  if (matches?.length !== 1) {
    gaps.push({ code: 'event-unit-definition', note: `原素材未唯一命中 ${name}（候选 ${matches?.length ?? 0}）` })
    continue
  }
  referencedIds.push(matches[0].key)
}
for (const entry of setupRaw.dead_pile ?? []) {
  const matches = typeof entry.ref === 'string' ? catalog.aliases.get(entry.ref) : null
  if (matches?.length === 1) referencedIds.push(matches[0].key)
}

const RAW_UNIT_TABLES = ['units_inf_div.json', 'units_hq.json', 'units_transport.json', 'units_air.json',
  'units_air_army_hq.json', 'units_luftflotte_hq.json', 'units_formation.json']
const rawById = {}
for (const file of RAW_UNIT_TABLES) {
  const document = await read('data', file)
  for (const row of document.units ?? []) if (row?.id) rawById[row.id] = row
}

function definitionSummary(id) {
  const definition = catalog.definitions.get(id)
  if (!definition) throw new Error(`剧本 06 引用了不存在的定义 ${id}`)
  const source = definition.source
  const combatProfile = scorpionGroundProfile(definition, 'combat')
  const moveProfile = scorpionGroundProfile(definition, 'move')
  const symbols = scorpionCombatSymbols(definition)
  return { name: source.name, side: source.side, kind: definition.kind, re: source.re,
    sourceId: definition.sourceId, abilities: source.abilities ?? [], category: source.category ?? null,
    hqKind: source.hqKind ?? null, combatClass: symbols.combatClass, antiTank: symbols.antiTank,
    combatStats: source.faces.combat?.stats ?? null, moveStats: source.faces.move?.stats ?? null,
    moveProfile: combatProfile ? { mobility: combatProfile.mobility, allowance: combatProfile.allowance } : null,
    moveFaceProfile: moveProfile ? { mobility: moveProfile.mobility, allowance: moveProfile.allowance } : null,
    faces: { combat: source.faces.combat?.asset ?? null, move: source.faces.move?.asset ?? null } }
}
const definitions = {}
const rebuild = {}
for (const id of referencedIds) {
  const summary = definitionSummary(id)
  definitions[id] = summary
  rebuild[id] = rebuildProfile(summary, rawById[summary.sourceId])
}

const terrain = campaignTerrain(playable, () => 'volga')
const edgeKeyOf = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`)
// 06 的初始轨距按 p.43 的苏制/Wrong Gauge 标记登记，不套用 S01 全图基线（缺口见 campaign.gaps）。
const gaugeMap = campaignMapInPlayArea(geometry, { kind: 'all-map' })
const gaugeTerrain = campaignTerrain(gaugeMap, () => 'volga')
const gauge = dnieperInitialRailGauge({ map: gaugeMap, railAt: gaugeTerrain.railAt })
const mapGraph = { neighbors: {}, cities: {}, terrains: {}, edges: {}, railGauge: {} }
const seenEdges = new Set()
let undisputedEdges = 0
for (const hex of hexIds) {
  mapGraph.neighbors[hex] = [...playable.neighbors(hex)]
  const terrains = terrain.terrainAt(hex)
  mapGraph.terrains[hex] = terrains ? [...terrains] : []
  const city = geometry.cityOf(hex)
  if (city) mapGraph.cities[hex] = { name: city.city, level: city.level ?? null }
  for (const near of playable.neighbors(hex)) {
    const key = edgeKeyOf(hex, near)
    if (seenEdges.has(key)) continue
    seenEdges.add(key)
    const connection = playable.connection(hex, near)
    if (!connection || connection.disputedFields.length) continue
    const source = connection.sourceEdges[0]
    if (!source || source.river_pending) continue
    const edge = {}
    const rail = terrain.railAt(hex, near)
    if (rail) edge.rail = typeof rail === 'string' ? rail : 'single'
    const crossing = terrain.crossingAt(hex, near)
    if (crossing) {
      if (crossing.routes.includes('road')) edge.road = 'road'
      else if (crossing.routes.includes('track')) edge.road = 'track'
      if (crossing.barrier !== 'none') edge.river = crossing.barrier
      if (crossing.barrier !== 'none' && crossing.routes.length > 0) edge.bridge = true
    } else if (source.blocked_kind) {
      edge.river = 'blocked'
    }
    if (source.river_class === 'dnieper') edge.riverName = 'dnieper'
    mapGraph.edges[key] = edge
    undisputedEdges++
    if (edge.rail) mapGraph.railGauge[key] = gauge[key] ?? 'axis'
  }
}
gaps.push({ code: 'no-barrage', note: '剧本 06 p.43：不使用炮兵弹幕标记（Artillery Barrage markers are not used）' })
gaps.push({ code: 'objective-victory', note: '剧本 06 p.43：苏军须造成罗马尼亚崩溃（2.5b）方胜，轴心阻止即胜；无 VP 累计。原生胜利只按 VP 结算，未接罗马尼亚崩溃判定' })
gaps.push({ code: 'variable-repls-halved', note: '剧本 06 p.43：两张补员表各掷一次，结果除以 2 向上取整；AR# 与 Eq Repl 不同取较高值。原生未接该减半取整口径' })
gaps.push({ code: 'rvgk-minimum-exemption', note: '剧本 06 p.43：苏军豁免 3.5b RVGK 盒最低数量限制；原生重建仍按 RVGK 最低量校验' })
gaps.push({ code: 'no-luftflotte-4', note: '剧本 06 p.43：Luftflotte 4 HQ 不在场，轴心无任务格限制（2.2d）；原生任务格限制未接' })
gaps.push({ code: 'fortress-announced', note: '剧本 06 p.43：Iasi C26.20 与 Odessa C55.04 已宣布要塞（2 德 1 罗）；原生要塞围困/判定未接' })
gaps.push({ code: 'rail-cap', note: '剧本 06：苏军铁路运力 4、轴心 5，Reserve 7/4；原生未按剧本改运力表' })
gaps.push({ code: 'rail-gauge-markers', note: '剧本 06 p.43：苏制轨距 C31.29、C45.27、C50.16、C58.11 已登记 Railhead；Wrong Gauge C35.35、C41.35、C44.26 只在 opening.mapMarkers，轨距转换判定未接' })
gaps.push({ code: 'off-map-air-bases', note: '剧本 06 p.43：苏军可在地图外两个 3 级空军基地驻机，各距 C 图东缘 10 格，免费整补、可放到达 SP 空运、无巡逻区、免疫轴心空袭；原生地图外盒与这些能力未接' })
gaps.push({ code: 'kessel-kg-markers', note: '剧本 06 p.43：Kessel HQ 与 KG Vorman/Breith 以初设条目出现，未进 units（计入 setup-kind）；指挥归属/编组判定未接' })
gaps.push({ code: 'supply-sources-axis', note: '剧本 06 数据包轴心补给源为 missing（原始库无该字段）；按 2.1a 图缘待补' })
gaps.push({ code: 'composite-map-image', note: '剧本 06 只用 C 图；可用底图仍为 A–D 合版 4-Map-Composite-Final.png，数据只载 C 图格' })

const frontHqIds = {}
for (const [id, unit] of Object.entries(units)) {
  if (unit.hqKind !== 'front') continue
  const name = definitions[unit.definition]?.name ?? ''
  const match = /^Sov HQ (\d)(?:st|nd|rd|th) Ukr Front$/.exec(name)
  if (match) frontHqIds[Number(match[1])] = id
}
const resolveCampaignDefinition = (ref) => {
  const matches = catalog.aliases.get(ref)
  if (matches?.length !== 1) return null
  const summary = definitions[matches[0].key]
  if (!summary) return null
  return { definition: matches[0].key, name: summary.name, side: summary.side ?? null,
    kind: summary.kind, re: typeof summary.re === 'number' ? summary.re : null }
}
const turnDates = new Map()
for (const row of Array.isArray(reinforcementsRaw) ? reinforcementsRaw : []) {
  if (Number.isInteger(row?.turn) && typeof row?.date === 'string' && !turnDates.has(row.turn)) turnDates.set(row.turn, row.date)
}
const reserveCounts = {
  axis: Number(setupRaw.meta?.reserve_markers?.axis ?? 0),
  soviet: Number(setupRaw.meta?.reserve_markers?.soviet ?? 0),
}
const campaign = buildDnieperCampaignState({ gaps, deadPile: setupRaw.dead_pile ?? [],
  objectives: objectivesRaw, reinforcementSchedule: reinforcementsRaw, resolveDefinition: resolveCampaignDefinition,
  frontHqIds, turnDates, reserveCounts })
// 06 专属初设：第 2、3 乌克兰方面军进攻第 5 回合；轴心先手，苏军先设置。
// 第 2 方面军 HQ 初设格 C29.35 超出 C 图网格，姿态保留但 hqId=null（登记缺口）。
campaign.fronts = [
  { front: 2, hqId: frontHqIds[2] ?? null, side: 'soviet', posture: 'offensive', turnsInPosture: 5,
    minTurnsInPosture: 3, maxOffensiveTurns: 9, lockOffensiveUntilTurn: null },
  { front: 3, hqId: frontHqIds[3], side: 'soviet', posture: 'offensive', turnsInPosture: 5,
    minTurnsInPosture: 3, maxOffensiveTurns: 9, lockOffensiveUntilTurn: null },
].filter((front) => front.front === 2 || front.hqId)
gaps.push({ code: 'front-2-hq-off-map', note: '剧本 06 p.43：第 2 乌克兰方面军 HQ 初设格 C29.35 超出 C 图 0–33 行网格；导出保留进攻姿态但 hqId=null，待勘误' })
campaign.barrageMarkers = []
campaign.initiative.firstTurn = { first: 'axis', source: 'TTW Scenario 6 p.43' }
campaign.gaps = campaign.gaps.filter((gap) => gap.code !== 'april-turn-dates' && gap.code !== 'front-hq-unresolved')
const aprilTurns = [...turnDates].filter(([, date]) => date.startsWith('1944-04')).map(([turn]) => turn).sort((a, b) => a - b)
campaign.weather.april = { ...campaign.weather.april, turns: aprilTurns }

const supplySources = { axis: [], soviet: [] }
const supplySourceRows = await readPack('supply-sources.json')
for (const side of ['axis', 'soviet']) {
  for (const group of supplySourceRows.sides?.[side]?.sources ?? []) {
    for (const printed of group.hexes ?? []) {
      const hex = resolvePrinted(printed)
      if (hex) supplySources[side].push(hex)
    }
  }
}

const supply = { axis: {}, soviet: {} }

const MAP_IMAGE = '4-Map-Composite-Final.png'
// 地图随 Godot 项目走：地图文件放在 godot/assets/images，导出包只写 res:// 相对路径。
const projectImages = fileURLToPath(new URL('../godot/assets/images/', import.meta.url))
const imageDirectory = 'res://assets/images'
const imageSize = await pngSize(join(projectImages, MAP_IMAGE))
const centerByHex = new Map(hexes.items.filter((hex) => Array.isArray(hex.center_px))
  .map((hex) => [campaignHexKey(hex.hex_id), hex.center_px]))
const hexCenters = {}
for (const hex of hexIds) {
  const center = centerByHex.get(hex)
  if (!Array.isArray(center) || center.length !== 2) throw new Error(`剧本 06 的格心缺失：${hex}`)
  hexCenters[hex] = [Math.round(center[0] * 10) / 10, Math.round(center[1] * 10) / 10]
}
const pitch = campaignPitch(hexes.items)
const hexLayout = { scale: Math.round((pitch / 92.886) * 1e4) / 1e4,
  radius: Math.round(pitch * 0.62), width: imageSize.width, height: imageSize.height, hexes: hexCenters }
const model = { width: imageSize.width, height: imageSize.height, map: MAP_IMAGE, imageDirectory, boxes: [],
  labels: { title: setupRaw.meta?.title ?? '第三冬', map: 'C 图（A–D 合版底图）', empty: '空', hidden: '仅本方可见',
    cycle: '查看这个格的下一页算子' } }

const schedule = {}
const reinforcementCounts = {}
for (const [turn, sides] of [...reinforcement.schedule.entries()].sort(([a], [b]) => a - b)) {
  schedule[String(turn)] = { axis: sides.axis, soviet: sides.soviet }
  reinforcementCounts[String(turn)] = { axis: sides.axis.length, soviet: sides.soviet.length }
}
const supplyOrders = reinforcement.entries.flatMap((order) => {
  if (order.status !== 'pending' || order.ref !== 'Supply Point') return []
  const match = /^原文:\s*(\d+)\s*SP$/.exec(order.note ?? '')
  return match ? [{ orderId: order.id, sp: Number(match[1]) }] : []
})
const bindings = {}
for (const order of reinforcement.entries) if (order.status === 'classified') bindings[order.id] = [order.id]
// 06 不启用 S01 的 Railhead/轨距初始化（该表按 S01 p.1 全图书写，对只载 C 图的剧本不适用），登记缺口。
gaps.push({ code: 'rail-trace', note: '剧本 06 的初始轨距与铁路 trace 未接；导出保留 Railhead 标记但不启用 S01 轨距初始化' })
const reinforcementBoards = dnieperCampaignBoards({ playable, map: geometry, terrain, catalog })
function openingBase() {
  const counters = Object.fromEntries(setup.counters.map((counter) => [counter.id,
    { ...counter, location: { kind: 'map', hex: counter.hex } }]))
  return { counters, units, pieces, dumps, airBases, hedgehogs, railheads,
    edgeSupplySources: supplySources, initialRailheadMarkers: railheads }
}
const baseState = { ...openingBase(), turn: 1, when: { date: '1944-04-08', scenarioId: SCENARIO },
  hexControl: {}, ferries: [], weather: { ground: 'mud', flight: 'limited' }, weatherHistory: { ice: false } }
const firstTurnSites = {}
const firstTurnCandidates = {}
for (const side of ['axis', 'soviet']) {
  const state = { ...baseState, cursor: { first: 'axis', phasing: side, phase: 'reinforcement' },
    reinforcement: { stage: 'ordinary', window: { segment: 'scheduled', settledOrders: [], rolls: [] } } }
  const context = reinforcementBoards.reinforcementForState(state, { schedule: reinforcement.schedule,
    bindings: new Map(), resolveHex: (hex) => playable.resolveHex(hex), arrivalSites: () => [] })
  const sites = context.arrivalSites(state)
  firstTurnSites[side] = sites
  firstTurnCandidates[side] = {}
  for (const order of reinforcement.schedule.get(1)?.[side] ?? []) {
    if (order.status !== 'classified' || order.operation.kind !== 'arrival') continue
    firstTurnCandidates[side][order.id] = [...campaignArrivalCandidates(order.operation, side,
      order.counterKind === 'aircraft', sites).keys()].sort()
  }
}
const reinforcementView = { groups: reinforcement.groups, schedule, counts: reinforcementCounts, bindings,
  supplyOrders, formationHeadings: reinforcement.formationHeadings,
  axisSupplyCities: geometry.cities.filter(({ city }) => ['Iasi', 'Odessa'].includes(city))
    .map(({ city, hexes }) => ({ city, hexes })),
  firstTurn: { sites: firstTurnSites, candidates: firstTurnCandidates } }

const opening = {
  units, pieces, lossChoices: [], pool: airPool, dumps,
  replacementHoldings: { axis: { pax: 0, ally: 0 }, soviet: { pax: 0, ally: 0 } },
  weather: { ground: 'mud', flight: 'limited' }, first: 'axis',
  airBases, hedgehogs, fortresses: [], rvgkMarkers: [], railheads,
  hexControl: {}, mapMarkers, supplyTons, transportMarkers,
  scenarioId: SCENARIO, date: '1944-04-08', turns: 6, vp: 0,
}
const deployment = { airBases, alertProfiles: {}, controlSites: [], frontControl: {} }
const fingerprint = createHash('sha256')
  .update(JSON.stringify([hexIds, Object.keys(units).sort(), Object.keys(mapGraph.edges).sort()]))
  .digest('hex')
const manifest = { version: 1, workId: 'third-winter', scenarioId: SCENARIO, rulesVersion: '4.3', fingerprint,
  hexIds, opening, deployment, campaign,
  view: { catalog: { definitions, markers, rebuild }, mapGraph, supplySources, supply, model, hexLayout,
    reinforcement: reinforcementView,
    firstTurn: { number: 1, date: '1944-04-08', ground: 'mud', flight: 'limited', vp: 0 },
    scenario: { id: SCENARIO, title: setupRaw.meta?.title ?? '', turns: 6,
      maps: setupRaw.meta?.maps ?? '', first: 'axis',
      randomEvents: false, rvgkMinimum: false, missionHexRestriction: false,
      fortresses: ['C26.20', 'C55.04'],
      offMapAir: { bases: 2, level: 3, distanceFromEastEdge: 10, freeRefit: true,
        canReceiveSP: true, patrolZone: false, immuneToAxisAir: true },
      railGauge: { soviet: ['C31.29', 'C45.27', 'C50.16', 'C58.11'],
        wrong: ['C35.35', 'C41.35', 'C44.26'] },
      reserveMarkers: reserveCounts } } }
if (!/^[0-9a-f]{64}$/.test(manifest.fingerprint)) throw new Error('剧本 06 指纹缺失或不是 64 位十六进制')
await mkdir(dirname(resolve(output)), { recursive: true })
await writeFile(resolve(output), JSON.stringify(manifest) + '\n')
console.log(`已生成 06 初设数据 · ${hexIds.length} 格 · ${Object.keys(units).length} 枚地面算子 · ` +
  `${pieces.length} 架在盘飞机 + ${airPool.length} 架待放置 · ${undisputedEdges} 条格边 · ` +
  `${reinforcement.entries.length} 条增援令 · ${Object.keys(dumps).length} 个补给堆 · ${resolve(output)}`)
