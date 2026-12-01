import { mkdir, open, readFile, writeFile } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { campaignHexKey } from '../src/import/hex-id.ts'
import { loadKirovogradScenario } from '../src/import/kirovograd-scenario.ts'
import { ttwCampaignPlayArea } from '../src/ttw/campaign/play-area-files.mjs'
import { prepareKirovogradOpening } from '../src/match/kirovograd-opening.ts'
import { scorpionGroundProfile } from '../src/import/ground-profile.ts'
import { scorpionCombatSymbols } from '../src/import/scorpion-combat-symbols.ts'
import { scorpionArtillery } from '../src/import/scorpion-artillery.ts'

// 剧本 09 基洛沃格勒装甲防御：把 TS 已装配的初设、增援、胜利与地图窗口导出成 Godot 原生开局包。
// 只读 TypeScript 权威层，不重算规则、不推断原文没有的字段。
const dist = fileURLToPath(new URL('../../../dist/', import.meta.url))
const [root, output = join(dist, 'godot', '09-opening-data.json')] = process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录，可另传输出路径')

const SCENARIO = '09-kirovograd-armor-defense'
const projectMapRoot = fileURLToPath(new URL('../godot/data/map/', import.meta.url))
const read = async (...parts) => {
  const path = parts[0] === '地图数据库'
    ? join(projectMapRoot, ...parts)
    : join(resolve(root), ...parts)
  return JSON.parse((await readFile(path, 'utf8')).replace(/^\uFEFF/, ''))
}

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
    for (let index = 1; index < rows.length; index++) {
      gaps.push(Math.abs(rows[index].center_px[1] - rows[index - 1].center_px[1]))
    }
  }
  gaps.sort((left, right) => left - right)
  const median = gaps[Math.floor(gaps.length / 2)]
  if (!Number.isFinite(median) || median <= 0) throw new Error('无法从 map_hexes.json 推出战役格距')
  return median
}

const data = await loadKirovogradScenario(read, ttwCampaignPlayArea(SCENARIO))
const prepared = prepareKirovogradOpening(data)
const hexIds = [...data.map.availableHexes].sort()
const catalog = data.catalog

const KIND_LABELS = new Set(['land', 'hq', 'transport'])
const GARRISON = { combat: false, mobility: 'leg', allowance: 0, printedRe: 0, actionRating: 0,
  attackCapable: false, strength: 0, combatClass: 'other', antiTank: 0, printedSteps: 1, currentRe: 0 }

/** 战役算子的地面档案：字段口径镜像 01 导出器与 scorpion-deployment.ts。 */
function groundUnit(counter) {
  const definition = catalog.definitions.get(counter.definition)
  const kind = counter.kind ?? definition?.kind
  if (!definition) throw new Error(`09 算子缺少定义：${counter.definition}`)
  const source = definition.source
  if (kind === 'air-army-hq' || kind === 'luftflotte-hq') {
    return { side: counter.side, ...GARRISON, definition: counter.definition, hex: '',
      stepsLost: counter.stepsLost ?? 0, fueled: false, kind }
  }
  const combatProfile = scorpionGroundProfile(definition, 'combat')
  const moveProfile = scorpionGroundProfile(definition, 'move')
  const staticGround = !combatProfile && !moveProfile
  const profile = combatProfile ?? moveProfile ?? { side: source.side, combat: false, mobility: 'leg', allowance: 0 }
  const stats = source.faces.combat?.stats
  const headquarters = kind === 'hq'
  const artillery = scorpionArtillery(definition, 'combat')
  const attackCapable = profile.combat && !headquarters && typeof stats?.attack === 'number' && stats.attack > 0 &&
    stats.defensiveOnly !== true && !artillery
  const strength = staticGround ? 0 : headquarters ? 5 : artillery ? 1
    : typeof stats?.attack === 'number' ? stats.attack : 0
  const rating = typeof stats?.artRange === 'number' ? stats.artRange : 0
  const printedRe = typeof source.re === 'number' ? source.re : 0
  const stepsLost = counter.stepsLost ?? 0
  return { ...profile, definition: counter.definition, hex: '', printedRe, actionRating: rating,
    attackCapable, strength, ...scorpionCombatSymbols(definition),
    formation: source.org?.parentFmt ?? undefined,
    hqKind: headquarters ? (source.hqKind ?? null) : undefined,
    abilities: source.abilities ?? [], printedSteps: printedRe >= 1 ? printedRe : 1,
    currentRe: Math.max(0, printedRe - stepsLost), stepsLost, fueled: false, kind }
}

function aircraftPiece(counter) {
  const location = counter.location?.kind === 'dead-pile' ? { kind: 'dead-pile' } : { kind: 'off-map-air' }
  return { id: counter.id, kind: 'aircraft', side: counter.side, definition: counter.definition,
    location, stepsLost: counter.stepsLost ?? 0, reduced: (counter.stepsLost ?? 0) > 0, active: true }
}

const units = {}
const availableUnits = {}
const pieces = []
for (const [id, counter] of Object.entries(prepared.opening.counters)) {
  const kind = counter.kind ?? catalog.definitions.get(counter.definition)?.kind
  if (kind === 'aircraft') {
    pieces.push(aircraftPiece({ ...counter, id }))
    continue
  }
  if (!KIND_LABELS.has(kind)) continue
  const unit = groundUnit(counter)
  if (counter.location?.kind === 'map') {
    unit.hex = counter.location.hex
    units[id] = unit
  } else if (counter.location?.kind === 'available') {
    availableUnits[id] = unit
  }
}

const dumps = {}
for (const [side, byHex] of Object.entries(prepared.opening.supplyDumps ?? {})) {
  for (const [hex, points] of Object.entries(byHex)) {
    dumps[`supply:${side}:${hex}`] = { side, tokens: points, location: 'on-map', hex }
  }
}

// 警戒营池与模板：初设抽签从池里无放回抽取，原生只克隆模板，不重算地面档案。
const alertPool = Object.entries(prepared.opening.counters)
  .filter(([id]) => id.startsWith('09:alert:'))
  .map(([id, counter]) => ({ id, definition: counter.definition }))
const alertProfiles = {}
for (const { definition } of alertPool) {
  if (alertProfiles[definition]) continue
  const template = groundUnit({ definition, side: 'axis', kind: 'land' })
  alertProfiles[definition] = template
}

const setupSteps = prepared.context.setupPlan.steps.map((step) => ({
  id: step.id, side: step.side, kind: step.kind,
  ...(step.counterId ? { counterId: step.counterId } : {}),
  ...(step.destinations ? { destinations: [...step.destinations] } : {}),
  ...(step.count !== undefined ? { count: step.count } : {}),
  ...(step.hex ? { hex: step.hex } : {}),
}))
const setupPools = {}
for (const [key, pool] of Object.entries(prepared.context.setupPlan.pools ?? {})) {
  setupPools[key] = { side: pool.side, counterIds: [...pool.counterIds] }
}

// 目录切片：只导出本剧本引用到的定义与地图标记面，保持 GDScript 不接触原始目录格式。
const referencedIds = new Set([
  ...Object.values(units).map((unit) => unit.definition),
  ...Object.values(availableUnits).map((unit) => unit.definition),
  ...pieces.map((piece) => piece.definition),
  ...Object.keys(alertProfiles),
])
const definitions = {}
for (const id of referencedIds) {
  const definition = catalog.definitions.get(id)
  if (!definition) throw new Error(`09 引用了不存在的定义 ${id}`)
  const source = definition.source
  const combatProfile = scorpionGroundProfile(definition, 'combat')
  const moveProfile = scorpionGroundProfile(definition, 'move')
  const symbols = scorpionCombatSymbols(definition)
  definitions[id] = { name: source.name, side: source.side, kind: definition.kind, re: source.re,
    sourceId: definition.sourceId, abilities: source.abilities ?? [], category: source.category ?? null,
    hqKind: source.hqKind ?? null, combatClass: symbols.combatClass, antiTank: symbols.antiTank,
    combatStats: source.faces.combat?.stats ?? null, moveStats: source.faces.move?.stats ?? null,
    moveProfile: combatProfile ? { mobility: combatProfile.mobility, allowance: combatProfile.allowance } : null,
    moveFaceProfile: moveProfile ? { mobility: moveProfile.mobility, allowance: moveProfile.allowance } : null,
    faces: { combat: source.faces.combat?.asset ?? null, move: source.faces.move?.asset ?? null } }
}

const markerRefs = ['Airbase Strength 1', 'Airbase Strength 2', 'Airbase Strength 3',
  ...[1, 2, 3, 4, 5].map((points) => `Supply Point ${points}`),
  ...[1, 2, 3, 4, 5].map((tons) => `Supply Ton ${tons}T`),
  ...[1, 2, 3].map((steps) => `Step Loss ${steps}`),
  'DG (Disorganized)', 'Axis Reserve', 'Sov Reserve', 'Out of Supply', 'Low/Exhausted', 'Exhausted',
  'Trainbusting - Axis', 'Trainbusting - Allied', ...[1, 2, 3, 4].map((level) => `Hedgehog ${level}`)]
const markers = {}
for (const ref of markerRefs) {
  const matches = catalog.aliases.get(ref)
  if (matches?.length !== 1) continue
  const faces = matches[0].source.faces
  if (!faces.combat?.asset && !faces.move?.asset) continue
  markers[ref] = { combat: faces.combat?.asset ?? null, move: faces.move?.asset ?? null }
}

// 地图图与格心：D 图窗口在 A–D 合版图内，沿用 01 导出的实测格心口径。
const hexes = await read('地图数据库', 'map_hexes.json')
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
  if (!Array.isArray(center) || center.length !== 2) throw new Error(`09 的格心缺失：${hex}`)
  hexCenters[hex] = [Math.round(center[0] * 10) / 10, Math.round(center[1] * 10) / 10]
}
const pitch = campaignPitch(hexes.items)
const hexLayout = { scale: Math.round((pitch / 92.886) * 1e4) / 1e4,
  radius: Math.round(pitch * 0.62), width: imageSize.width, height: imageSize.height, hexes: hexCenters }
const model = { width: imageSize.width, height: imageSize.height, map: MAP_IMAGE, imageDirectory, boxes: [],
  labels: { title: '第三冬 · 基洛沃格勒装甲防御', map: 'D 图 1.23–31.35', empty: '空', hidden: '仅本方可见',
    cycle: '查看这个格的下一页算子' } }

const edgeKeyOf = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`)
const mapGraph = { neighbors: {}, cities: {}, terrains: {}, edges: {}, railGauge: {} }
const cityByHex = new Map(hexes.items.filter((hex) => typeof hex.city_name === 'string')
  .map((hex) => [campaignHexKey(hex.hex_id), hex.city_name]))
const seenEdges = new Set()
for (const hex of hexIds) {
  mapGraph.neighbors[hex] = [...data.map.neighbors(hex)]
  const terrains = data.terrain.terrainAt(hex)
  mapGraph.terrains[hex] = terrains ? [...terrains] : []
  const city = cityByHex.get(hex)
  if (city) mapGraph.cities[hex] = { name: city }
  for (const near of data.map.neighbors(hex)) {
    const key = edgeKeyOf(hex, near)
    if (seenEdges.has(key)) continue
    seenEdges.add(key)
    const edge = {}
    const rail = data.terrain.railAt?.(hex, near)
    if (rail) edge.rail = typeof rail === 'string' ? rail : 'single'
    const crossing = data.terrain.crossingAt?.(hex, near)
    if (crossing) {
      if (crossing.routes.includes('road')) edge.road = 'road'
      else if (crossing.routes.includes('track')) edge.road = 'track'
      if (crossing.barrier !== 'none') edge.river = crossing.barrier
      if (crossing.barrier !== 'none' && crossing.routes.length > 0) edge.bridge = true
    }
    mapGraph.edges[key] = edge
  }
}

const schedule = {}
for (const [turn, sides] of [...data.reinforcement.schedule.entries()].sort(([a], [b]) => a - b)) {
  schedule[String(turn)] = {
    axis: sides.axis.map(({ id, definition, side }) => ({ id, definition, side })),
    soviet: sides.soviet.map(({ id, definition, side }) => ({ id, definition, side })),
  }
}

const supplySources = { axis: [], soviet: [] }
for (const [side, list] of Object.entries(prepared.opening.edgeSupplySources ?? {})) {
  supplySources[side] = [...list]
}

const fingerprint = createHash('sha256')
  .update(JSON.stringify([hexIds, Object.keys(units).sort(), Object.keys(mapGraph.edges).sort()]))
  .digest('hex')

const opening = {
  units, availableUnits, pieces, dumps, alertPool, alertProfiles,
  weather: { ...data.opening.weather }, first: data.opening.first,
  dates: [...data.dates], kirovogradHex: data.kirovogradHex,
}
const manifest = {
  version: 1, workId: 'third-winter', scenarioId: SCENARIO, rulesVersion: '4.3', fingerprint,
  hexIds, opening, deployment: { airBases: [] },
  setup: { order: [...data.setupOrder], steps: setupSteps, pools: setupPools, kirovogradHex: data.kirovogradHex },
  view: {
    catalog: { definitions, markers }, mapGraph, hexLayout, model,
    scenario: { title: '基洛沃格勒装甲防御', turns: data.dates.length, maps: 'D 图 1.23–31.35', first: data.opening.first },
    dates: [...data.dates],
    firstTurn: { number: 1, date: data.dates[0], ground: data.opening.weather.ground,
      flight: data.opening.weather.flight, vp: 0 },
    reinforcement: { schedule },
    supplySources,
  },
}
await mkdir(dirname(resolve(output)), { recursive: true })
await writeFile(resolve(output), JSON.stringify(manifest) + '\n')
console.log(`已生成 09 初设数据 · ${hexIds.length} 格 · ${Object.keys(units).length} 枚在盘算子 · ` +
  `${Object.keys(availableUnits).length} 枚待放置 · ${pieces.length} 架飞机 · ` +
  `${Object.keys(mapGraph.edges).length} 条格边 · ${Object.keys(definitions).length} 个定义 · ${resolve(output)}`)
