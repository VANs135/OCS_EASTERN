import { mkdir, open, readFile, writeFile } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { campaignHexKey } from '../src/import/hex-id.ts'
import { prepareCampaignSetup } from '../src/import/campaign-setup.ts'
import { prepareCampaignReinforcements } from '../src/import/campaign-reinforcements.ts'
import { campaignTerrain } from '../src/import/campaign-terrain.ts'
import { scorpionGroundProfile } from '../src/import/ground-profile.ts'
import { scorpionCombatSymbols } from '../src/import/scorpion-combat-symbols.ts'
import { scorpionArtillery } from '../src/import/scorpion-artillery.ts'
import { loadThirdWinterV2Units } from '../src/import/unit-v2.ts'
import { campaignMapInPlayArea, ttwCampaignPlayArea } from '../src/ttw/campaign/play-area.ts'
import { dnieperInitialRailGauge } from '../src/match/dnieper-initial-gauge.ts'
import { prepareDnieperBoard } from '../src/match/dnieper-opening.ts'
import { dnieperCampaignBoards } from '../src/match/dnieper-campaign-boards.ts'
import { dnieperGroundMovementBoard } from '../src/match/dnieper-ground-movement.ts'
import { campaignArrivalCandidates } from '../src/ttw/campaign/arrival-sites.ts'
import { buildDnieperCampaignState } from '../src/import/ttw-dnieper-campaign.ts'
import { rebuildProfile } from './dnieper-rebuild-table.mjs'

// 剧本 01 是覆盖全部专规的验收底座：774 条初设、A-D 四图 8680 格、63 回合。
// 本导出器只产出原生引擎需要的最小只读切片（初设算子 + 地图图 + 印刷目录），
// 不重算任何规则，数值一律来自 TypeScript 权威层。
const dist = fileURLToPath(new URL('../../../dist/', import.meta.url))
const [root, output = join(dist, 'godot', '01-opening-data.json')] = process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录，可另传输出路径')

const SCENARIO = '01-dnepr-battles'
const read = async (...parts) =>
  JSON.parse((await readFile(join(resolve(root), ...parts), 'utf8')).replace(/^\uFEFF/, ''))

/** PNG 头部只读 24 字节，避免为尺寸把 11 MB 的合版图整张读进内存。 */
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

/** 战役图格距取同列相邻行距的中位数；08 的 92.886 只是计数器基准。 */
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
    for (let index = 1; index < rows.length; index++) {
      gaps.push(Math.abs(rows[index].center_px[1] - rows[index - 1].center_px[1]))
    }
  }
  gaps.sort((left, right) => left - right)
  const median = gaps[Math.floor(gaps.length / 2)]
  if (!Number.isFinite(median) || median <= 0) throw new Error('无法从 map_hexes.json 推出战役格距')
  return median
}

const [hexes, edges, catalog, setupRaw, reinforcementsRaw, objectivesRaw] = await Promise.all([
  read('地图数据库', 'map_hexes.json'), read('地图数据库', 'map_edges.json'),
  loadThirdWinterV2Units((file) => read('data', file)), read('scenarios', SCENARIO, 'setup.json'),
  read('scenarios', SCENARIO, 'reinforcements.json'), read('scenarios', SCENARIO, 'objectives.json'),
])
const geometry = indexTtwCampaignMap(hexes, edges)
const playable = campaignMapInPlayArea(geometry, ttwCampaignPlayArea(SCENARIO))
if (!playable) throw new Error('剧本 01 的可玩区域为空')
const setup = prepareCampaignSetup(setupRaw, catalog.aliases, geometry, playable)
const board = prepareDnieperBoard({ setup, setupRaw, catalog, map: geometry, playable })
const reinforcement = prepareCampaignReinforcements(reinforcementsRaw, catalog.aliases, geometry, playable)

const KIND_LABELS = new Set(['land', 'hq', 'transport', 'air-army-hq', 'luftflotte-hq'])
const GARRISON = { combat: false, mobility: 'leg', allowance: 0, printedRe: 0, actionRating: 0,
  attackCapable: false, strength: 0, combatClass: 'other', antiTank: 0, printedSteps: 1, currentRe: 0 }

const hexIds = [...playable.availableHexes].sort()

/**
 * 战役算子的地面档案：与 campaignMovementProfiles 同源——combat 面缺失时回落到 move 面
 * （炮兵等防御单位只有背面才有 MA/移动类）。字段口径镜像 scorpion-deployment.ts。
 */
function groundUnit(counter) {
  const definition = catalog.definitions.get(counter.definition)
  const kind = counter.kind ?? definition?.kind
  const hex = counter.location?.hex
  if (!definition || !hex) throw new Error(`剧本 01 算子缺少定义或格号：${counter.id}`)
  const source = definition.source
  if (kind === 'air-army-hq' || kind === 'luftflotte-hq') {
    return { side: counter.side, ...GARRISON, definition: counter.definition, hex,
      stepsLost: counter.stepsLost ?? 0, fueled: false, kind }
  }
  const combatProfile = scorpionGroundProfile(definition, 'combat')
  const moveProfile = scorpionGroundProfile(definition, 'move')
  // 要塞等固定单位没有印刷 MA，战役层也不把它们算作地面移动单位；导出成 0 MP 的静态计数。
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
    throw new Error(`剧本 01 算子行动力不合法：${source.name} ${rating}`)
  }
  if (headquarters && throwRange !== null && throwRange !== undefined &&
      (typeof throwRange !== 'number' || !Number.isInteger(throwRange) || throwRange < 0)) {
    throw new Error(`剧本 01 指挥部投送范围不合法：${source.name}`)
  }
  // 12.3b：只有印刷了 dropRange 的 HQ 才建立投送源；方面军司令部（dropRange 为空）不投送。
  const canThrow = headquarters && typeof throwRange === 'number'
  // OCS 9.11：多步单位「每个 RE 一步」，所以步数取印刷 RE；1 RE 单位只有 1 步。
  // 不能按 move 面一律记 2 步：4 RE 师应为 4 步，否则已有 2 步损的师会被算成 0 步。
  const printedRe = typeof source.re === 'number' ? source.re : 0
  const printedSteps = printedRe >= 1 ? printedRe : 1
  // 初设已有步损的算子必须按 4.6 折算当前 RE，否则补给需求与重建都会按满编算。
  const currentRe = Math.max(0, printedRe - (counter.stepsLost ?? 0))
  return { ...profile, definition: counter.definition, hex, printedRe: source.re, actionRating: rating,
    attackCapable, strength, ...scorpionCombatSymbols(definition),
    formation: source.org?.parentFmt ?? undefined,
    hqKind: headquarters ? (source.hqKind ?? null) : undefined,
    abilities: source.abilities ?? [],
    headquarters: canThrow ? { throwRange, mobility: kessel ? 'leg' : 'truck', kessel } : undefined,
    traceDrawMobility: headquarters ? (kessel ? 'leg' : 'truck') : undefined,
    printedSteps, currentRe,
    stepsLost: counter.stepsLost ?? 0, fueled: false, kind }
}

function aircraftPiece(counter) {
  const definition = catalog.definitions.get(counter.definition)
  if (!definition) throw new Error(`剧本 01 飞机缺少定义：${counter.id}`)
  const location = counter.location?.kind === 'dead-pile' ? { kind: 'dead-pile' }
    : { kind: 'hex', hex: counter.location.hex }
  return { id: counter.id, kind: 'aircraft', side: counter.side, definition: counter.definition,
    location, stepsLost: counter.stepsLost ?? 0, reduced: (counter.stepsLost ?? 0) > 0, active: true }
}

const units = {}
const pieces = []
for (const [id, counter] of Object.entries(board.counters)) {
  const kind = counter.kind ?? catalog.definitions.get(counter.definition)?.kind
  if (kind === 'aircraft') {
    pieces.push(aircraftPiece({ ...counter, id }))
    continue
  }
  if (!KIND_LABELS.has(kind)) throw new Error(`剧本 01 出现未归类的算子：${id} ${kind}`)
  units[id] = groundUnit({ ...counter, id })
}

// 补给堆：战役层按 side → 格 → SP 点数记账，原生只读 side/tokens。
const dumps = {}
for (const [side, byHex] of Object.entries(board.supplyDumps ?? {})) {
  for (const [hex, points] of Object.entries(byHex)) {
    dumps[`supply:${side}:${hex}`] = { side, tokens: points, location: 'on-map', hex }
  }
}

const markerRefs = ['Airbase Strength 1', 'Airbase Strength 2', 'Airbase Strength 3',
  ...[1, 2, 3, 4, 5].map((points) => `Supply Point ${points}`),
  ...[1, 2, 3, 4, 5].map((tons) => `Supply Ton ${tons}T`),
  ...[1, 2, 3].map((steps) => `Step Loss ${steps}`),
  'DG (Disorganized)', 'Axis Reserve', 'Sov Reserve', 'Out of Supply', 'Low/Exhausted', 'Exhausted',
  'misc_fueled.png', 'misc_fueled-Sv.png',
  'Trainbusting - Axis', 'Trainbusting - Allied',
  ...[1, 2, 3, 4].map((level) => `Hedgehog ${level}`),
  'RVGK-1 Marker', 'RVGK-2 Marker', 'Railhead', 'Wrong Gauge', 'Pontoon Track Bridge',
  'Ge HQ 4 Pz Kessel']
const markers = Object.fromEntries(markerRefs.flatMap((ref) => {
  const matches = catalog.aliases.get(ref)
  if (matches?.length !== 1) return []
  const faces = matches[0].source.faces
  if (!faces.combat?.asset && !faces.move?.asset) return []
  return [[ref, { combat: faces.combat?.asset ?? null, move: faces.move?.asset ?? null }]]
}))

const gaps = []
const referencedIds = [...new Set([...Object.values(units).map((unit) => unit.definition),
  ...pieces.map((piece) => piece.definition),
  ...reinforcement.entries.filter((order) => order.status === 'classified').map((order) => order.definition)])]
// 事件 C-35 / R-15 需要、但初设与增援都未引用的两枚算子；定义仍取原素材，不另造。
const EVENT_DEFINITION_NAMES = ['Sov B-25', 'Ge 1 Mtn Div']
for (const name of EVENT_DEFINITION_NAMES) {
  const matches = catalog.aliases.get(name)
  if (matches?.length !== 1) {
    gaps.push({ code: 'event-unit-definition', note: `原素材未唯一命中 ${name}（候选 ${matches?.length ?? 0}）` })
    continue
  }
  referencedIds.push(matches[0].key)
}
// Dead Pile 里的算子同样要在目录里能按 definition 查回；解析失败留给 campaign.gaps。
const deadPileRaw = Array.isArray(setupRaw.dead_pile) ? setupRaw.dead_pile : []
for (const entry of deadPileRaw) {
  const matches = typeof entry.ref === 'string' ? catalog.aliases.get(entry.ref) : null
  if (matches?.length === 1) referencedIds.push(matches[0].key)
}

// 重建成本表（TTW 说明书 p.3）需要算子原始 type/nation/AR，这些字段不在目录摘要里。
const RAW_UNIT_TABLES = ['units_inf_div.json', 'units_hq.json', 'units_transport.json', 'units_air.json',
  'units_air_army_hq.json', 'units_luftflotte_hq.json', 'units_formation.json']
const rawById = {}
for (const file of RAW_UNIT_TABLES) {
  const document = await read('data', file)
  for (const row of document.units ?? []) if (row?.id) rawById[row.id] = row
}

function definitionSummary(id) {
  const definition = catalog.definitions.get(id)
  if (!definition) throw new Error(`剧本 01 引用了不存在的定义 ${id}`)
  const source = definition.source
  const combatProfile = scorpionGroundProfile(definition, 'combat')
  const moveProfile = scorpionGroundProfile(definition, 'move')
  const symbols = scorpionCombatSymbols(definition)
  return { name: source.name, side: source.side, kind: definition.kind, re: source.re,
    sourceId: definition.sourceId, abilities: source.abilities ?? [], category: source.category ?? null,
    hqKind: source.hqKind ?? null,
    combatClass: symbols.combatClass, antiTank: symbols.antiTank,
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

// 地图图：原生 rules/ 下所有 mapGraph 消费点只读 neighbors/terrains/cities/edges/railGauge。
// 边事实统一走 campaignTerrain，未裁定冲突边不导出（原生即视为不可通行）。
const terrain = campaignTerrain(playable, () => 'volga')
const edgeKeyOf = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`)
const gauge = dnieperInitialRailGauge({ map: playable, railAt: terrain.railAt })
const mapGraph = { neighbors: {}, cities: {}, terrains: {}, edges: {}, railGauge: {} }
const seenEdges = new Set()
const dnieperAdjacency = new Map()
const dnieperEstuaryHexes = new Set()
const riverCenters = new Map(hexes.items.filter((hex) => Array.isArray(hex.center_px))
  .map((hex) => [campaignHexKey(hex.hex_id), hex.center_px]))
let undisputedEdges = 0
for (const hex of hexIds) {
  mapGraph.neighbors[hex] = [...playable.neighbors(hex)]
  const terrains = terrain.terrainAt(hex)
  mapGraph.terrains[hex] = terrains ? [...terrains] : []
  const city = geometry.cityOf(hex)
  // 地图库已按 printed_name_read 读出 city_name；旧代码误取 city.name 导致 210 格全空。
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
      // campaignTerrain 只在桥（或可通行的封锁边）成立时才把 routes 传下来，
      // 所以“普通河/封锁边仍有 routes”本身就是桥在的证据。
      if (crossing.barrier !== 'none' && crossing.routes.length > 0) edge.bridge = true
    } else if (source.blocked_kind) {
      edge.river = 'blocked'
    }
    // river_class = dnieper 是地图库印刷河名，旧代码只保留 minor/major 等级而丢掉河名。
    if (source.river_class === 'dnieper') {
      edge.riverName = 'dnieper'
      for (const [a, b] of [[hex, near], [near, hex]]) {
        if (!dnieperAdjacency.has(a)) dnieperAdjacency.set(a, new Set())
        dnieperAdjacency.get(a).add(b)
      }
      if (source.lake_edge || source.blocked_kind) {
        dnieperEstuaryHexes.add(hex)
        dnieperEstuaryHexes.add(near)
      }
    }
    // 空白格边也要落盘：原生的 step_cost 以“边存在”为前提，缺边等于不可通行。
    mapGraph.edges[key] = edge
    undisputedEdges++
    if (edge.rail) mapGraph.railGauge[key] = gauge[key] ?? 'axis'
  }
}

// 上下游由地图库的 Dnieper 边网到河口的最短距离派生，不是原文逐边字段；
// 只用于 C-24/25 的“Dnepropetrovsk 及以下”定位，来源写在每条边的 riverFlowBasis。
if (dnieperAdjacency.size > 0) {
  if (dnieperEstuaryHexes.size === 0) {
    gaps.push({ code: 'dnieper-estuary-anchor', note: 'Dnieper 边网没有连到 lake/sea 边的格，无法派生上下游' })
  } else {
    const distance = new Map()
    const queue = []
    for (const hex of dnieperEstuaryHexes) {
      distance.set(hex, 0)
      queue.push(hex)
    }
    for (let index = 0; index < queue.length; index++) {
      const hex = queue[index]
      for (const next of dnieperAdjacency.get(hex) ?? []) {
        if (distance.has(next)) continue
        distance.set(next, distance.get(hex) + 1)
        queue.push(next)
      }
    }
    let missingFlow = 0
    const estuaryPoints = [...dnieperEstuaryHexes]
      .map((hex) => riverCenters.get(hex)).filter((point) => Array.isArray(point))
    const distanceToEstuary = (point) => Math.min(...estuaryPoints
      .map((other) => (point[0] - other[0]) ** 2 + (point[1] - other[1]) ** 2))
    for (const [key, edge] of Object.entries(mapGraph.edges)) {
      if (edge.riverName !== 'dnieper') continue
      const [a, b] = key.split('|')
      const left = distance.get(a)
      const right = distance.get(b)
      if (left === undefined || right === undefined) {
        missingFlow++
        continue
      }
      if (left === right) {
        // 河口/湖缘两边同距，上下游不再有意义；河湾环也先按到河口的欧氏距离定向。
        if (dnieperEstuaryHexes.has(a) && dnieperEstuaryHexes.has(b)) {
          edge.riverFlow = 'estuary'
          continue
        }
        const pa = riverCenters.get(a)
        const pb = riverCenters.get(b)
        if (!Array.isArray(pa) || !Array.isArray(pb)) {
          missingFlow++
          continue
        }
        const nearA = distanceToEstuary(pa)
        const nearB = distanceToEstuary(pb)
        if (!Number.isFinite(nearA) || !Number.isFinite(nearB) || nearA === nearB) {
          missingFlow++
          continue
        }
        edge.riverDownstreamHex = nearA < nearB ? a : b
        edge.riverFlowBasis = 'derived:map-graph-distance-to-estuary+euclidean-tiebreak'
        continue
      }
      edge.riverDownstreamHex = left < right ? a : b
      edge.riverFlowBasis = 'derived:map-graph-distance-to-estuary'
    }
    if (missingFlow > 0) {
      gaps.push({ code: 'dnieper-flow-unresolved', note: `${missingFlow} 条 Dnieper 边无法从河口距离定上下游` })
    }
  }
}
// Dnestr 在 map_edges.json 的 river_class 中没有身份值（只有 minor/major/dnieper）。
gaps.push({
  code: 'dnestr-river-identity',
  note: '地图库 river_class 无 Dnestr 身份，R-35/36 的“西岸邻河”格集合无法按河名筛出',
})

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
  if (Number.isInteger(row?.turn) && typeof row?.date === 'string' && !turnDates.has(row.turn)) {
    turnDates.set(row.turn, row.date)
  }
}
const reserveCounts = {
  axis: Number(setupRaw.meta?.reserve_markers_axis ?? 0),
  soviet: Number(setupRaw.meta?.reserve_markers_soviet ?? 0),
}
const campaign = buildDnieperCampaignState({ gaps, deadPile: deadPileRaw, objectives: objectivesRaw,
  reinforcementSchedule: reinforcementsRaw, resolveDefinition: resolveCampaignDefinition,
  frontHqIds, turnDates, reserveCounts })

const supplySources = { axis: [], soviet: [] }
for (const [side, list] of Object.entries(board.edgeSupplySources ?? {})) {
  for (const entry of list) {
    const hex = typeof entry === 'string' ? entry : entry?.hex
    if (typeof hex === 'string') supplySources[side]?.push(hex)
  }
}

// 开局补给 trace 对照：逐枚地面单位是否可追溯；原生 DnieperSupply 必须给出同一布尔。
const movement = dnieperGroundMovementBoard(playable, terrain, catalog.definitions, undefined, undefined, undefined,
  () => board.edgeSupplySources, board.initialRailheadMarkers ?? [])
const traceState = { ...board, turn: 1, weather: { ground: 'dry', flight: 'normal' }, weatherHistory: { ice: false } }
const supply = { axis: {}, soviet: {} }
for (const side of ['axis', 'soviet']) {
  const trace = movement.traceSupply?.(traceState, side)
  if (!trace) throw new Error(`剧本 01 ${side} 开局补给 trace 不可用`)
  for (const [id, counter] of Object.entries(board.counters)) {
    if (counter.side !== side || counter.location?.kind !== 'map' || counter.kind === 'aircraft') continue
    const friendly = trace.ground.friendly.get(id)
    if (!friendly) throw new Error(`剧本 01 ${side} 单位缺少地面 profile：${id}`)
    supply[side][id] = trace.network.hasTrace(counter.location.hex, friendly.profile.drawMobility)
  }
}

// 地图合版：A–D 四张扫描图拼成一张，格心直接取资料库判读出的 center_px。
// 命中判定与算子缩放都以实测格距为准，08 的 92.886 只作计数器基准比例。
const MAP_IMAGE = '4-Map-Composite-Final.png'
const imageDirectory = resolve(root, 'vmod', 'images')
const imageSize = await pngSize(join(imageDirectory, MAP_IMAGE))
const centerByHex = new Map(hexes.items.filter((hex) => Array.isArray(hex.center_px))
  .map((hex) => [campaignHexKey(hex.hex_id), hex.center_px]))
const hexCenters = {}
for (const hex of hexIds) {
  const center = centerByHex.get(hex)
  if (!Array.isArray(center) || center.length !== 2) throw new Error(`剧本 01 的格心缺失：${hex}`)
  hexCenters[hex] = [Math.round(center[0] * 10) / 10, Math.round(center[1] * 10) / 10]
}
const pitch = campaignPitch(hexes.items)
const hexLayout = { scale: Math.round((pitch / 92.886) * 1e4) / 1e4,
  radius: Math.round(pitch * 0.62), width: imageSize.width, height: imageSize.height, hexes: hexCenters }
const model = { width: imageSize.width, height: imageSize.height, map: MAP_IMAGE, imageDirectory, boxes: [],
  labels: { title: '第三冬 · 第聂伯河战役', map: 'A–D 全图合版', empty: '空', hidden: '仅本方可见',
    cycle: '查看这个格的下一页算子' } }

// 增援日程：672 条真实增援令按回合/方分组。原生只读这张表，不重算分类。
// 订单到算子的绑定在本剧本是逐条 1:1；未分类订单不绑定，保持待定。
const schedule = {}
const reinforcementCounts = {}
for (const [turn, sides] of [...reinforcement.schedule.entries()].sort(([left], [right]) => left - right)) {
  schedule[String(turn)] = { axis: sides.axis, soviet: sides.soviet }
  reinforcementCounts[String(turn)] = { axis: sides.axis.length, soviet: sides.soviet.length }
}
// 只有原文明确写“N SP”的补给点可绕过目录缺口；其余待定订单保持阻塞。
const supplyOrders = reinforcement.entries.flatMap((order) => {
  if (order.status !== 'pending' || order.ref !== 'Supply Point') return []
  const match = /^原文:\s*(\d+)\s*SP$/.exec(order.note ?? '')
  return match ? [{ orderId: order.id, sp: Number(match[1]) }] : []
})
const bindings = {}
for (const order of reinforcement.entries) {
  if (order.status === 'classified') bindings[order.id] = [order.id]
}
// 首回合到达格 oracle：由 TypeScript 的 HQ/可卸载格/机场 trace 计算，供原生逐格比对。
const reinforcementBoards = dnieperCampaignBoards({ playable, map: geometry, terrain, catalog,
  railheads: board.initialRailheadMarkers ?? [] })
const baseState = { ...board, turn: 1, weather: { ground: 'dry', flight: 'normal' }, weatherHistory: { ice: false } }
const firstTurnSites = {}
const firstTurnCandidates = {}
for (const side of ['axis', 'soviet']) {
  const state = { ...baseState, cursor: { first: 'soviet', phasing: side, phase: 'reinforcement' },
    reinforcement: { stage: 'ordinary', window: { segment: 'scheduled', settledOrders: [], rolls: [] } } }
  const context = reinforcementBoards.reinforcementForState(state, { schedule: reinforcement.schedule,
    bindings: new Map(), resolveHex: (hex) => playable.resolveHex(hex), arrivalSites: () => [] })
  const sites = context.arrivalSites(state)
  firstTurnSites[side] = sites
  firstTurnCandidates[side] = {}
  for (const order of reinforcement.schedule.get(1)?.[side] ?? []) {
    if (order.status !== 'classified' || order.operation.kind !== 'arrival') continue
    const choices = campaignArrivalCandidates(order.operation, side, order.counterKind === 'aircraft', sites)
    firstTurnCandidates[side][order.id] = [...choices.keys()].sort()
  }
}
const reinforcementView = { groups: reinforcement.groups, schedule, counts: reinforcementCounts,
  bindings, supplyOrders, formationHeadings: reinforcement.formationHeadings,
  // TTW Axis Player Booklet p.2: these four named cities carry the Axis city supply pool.
  axisSupplyCities: geometry.cities.filter(({ city }) => ['Vinnitsa', 'Uman', 'Lvov', 'Odessa'].includes(city))
    .map(({ city, hexes }) => ({ city, hexes })),
  firstTurn: { sites: firstTurnSites, candidates: firstTurnCandidates } }

const opening = {
  units, pieces, lossChoices: [], pool: [], dumps,
  // 战役补员银行：01 开局无存量，随回合/剧本 setup 累积。
  replacementHoldings: { axis: { pax: 0, ally: 0 }, soviet: { pax: 0, ally: 0 } },
  weather: { ground: 'dry', flight: 'normal' }, first: 'soviet',
  airBases: board.airBases ?? [],
  hedgehogs: Object.entries(board.hedgehogs ?? {}).map(([hex, hedgehog]) =>
    ({ hex, side: hedgehog.side, level: hedgehog.level })),
  fortresses: board.fortresses ?? [], rvgkMarkers: board.rvgkMarkers ?? {},
  railheads: board.initialRailheadMarkers ?? [],
  hexControl: board.hexControl ?? {},
}
const deployment = { airBases: board.airBases ?? [], alertProfiles: {}, controlSites: [], frontControl: {} }
// 包内容指纹：格网 + 算子 + 地图边，用于判定原生缓存与资料库是否同源。
const fingerprint = createHash('sha256')
  .update(JSON.stringify([hexIds, Object.keys(units).sort(), Object.keys(mapGraph.edges).sort()]))
  .digest('hex')
const manifest = { version: 1, workId: 'third-winter', scenarioId: SCENARIO, rulesVersion: '4.3',
  fingerprint,
  hexIds, opening, deployment, campaign,
  view: { catalog: { definitions, markers, rebuild }, mapGraph, supplySources, supply, model, hexLayout,
    reinforcement: reinforcementView,
    firstTurn: { number: 1, date: '1943-09-26', ground: 'dry', flight: 'normal', vp: 0 },
    scenario: { title: setupRaw.meta?.title ?? '', turns: setupRaw.meta?.turns ?? 0,
      maps: setupRaw.meta?.maps ?? '', first: setupRaw.meta?.first_player ?? '',
      // TTW Scenario 1 Set-Up Information: Reserve Markers 8 (Axis) / 10 (Soviet).
      reserveMarkers: { axis: 8, soviet: 10 } } } }
if (!/^[0-9a-f]{64}$/.test(manifest.fingerprint)) {
  throw new Error(`剧本 01 指纹缺失或不是 64 位十六进制：${manifest.fingerprint}`)
}
await mkdir(dirname(resolve(output)), { recursive: true })
await writeFile(resolve(output), JSON.stringify(manifest) + '\n')
console.log(`已生成 01 初设数据 · ${hexIds.length} 格 · ${Object.keys(units).length} 枚地面算子 · ` +
  `${pieces.length} 架飞机 · ${undisputedEdges} 条格边 · ${reinforcement.entries.length} 条增援令 · ${resolve(output)}`)
