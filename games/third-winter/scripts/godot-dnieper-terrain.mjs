import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { campaignTerrain } from '../src/import/campaign-terrain.ts'
import { campaignMapInPlayArea, ttwCampaignPlayArea } from '../src/ttw/campaign/play-area-files.mjs'
import { ttwOrdinaryTerrainCost } from '../src/ttw/ground-terrain.ts'

// 剧本 01 的逐边取费对照：干地、冻土、泥地三列 × 履带/轮式/步行。
// 取费镜像 campaign-movement-board 的普通分支：只结算目的格，Village 不另计。
// 伏尔加格边的渡口/冰面/工程桥另由 ttwVolgaMovementCost 定价，这里只给普通基线。
// 只导出原生数据包里真实存在的格边，保证与 mapGraph 一一对应。
const dist = fileURLToPath(new URL('../../../dist/', import.meta.url))
const [root, output = join(dist, 'godot', '01-terrain.json'), openingPath = join(dist, 'godot', '01-opening-data.json')] =
  process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录，可另传输出路径与 01 初设包路径')

const SCENARIO = '01-dnepr-battles'
const projectMapRoot = fileURLToPath(new URL('../godot/data/map/', import.meta.url))
const read = async (...parts) => {
  const path = parts[0] === '地图数据库'
    ? join(projectMapRoot, ...parts)
    : join(resolve(root), ...parts)
  return JSON.parse((await readFile(path, 'utf8')).replace(/^\uFEFF/, ''))
}
const [hexes, edges, openingRaw] = await Promise.all([
  read('地图数据库', 'map_hexes.json'), read('地图数据库', 'map_edges.json'),
  readFile(resolve(openingPath), 'utf8'),
])
const opening = JSON.parse(openingRaw)
const geometry = indexTtwCampaignMap(hexes, edges)
const playable = campaignMapInPlayArea(geometry, ttwCampaignPlayArea(SCENARIO))
if (!playable) throw new Error('剧本 01 的可玩区域为空')

const mobilities = ['track', 'truck', 'leg']
const groundColumns = { dry: 'dry', freeze: 'freeze', mud: 'mud' }
const cost = (value) => (value === 'all' ? 'all' : value)
const terrain = campaignTerrain(playable, () => 'volga')

const edgeFacts = {}
const costs = {}
const terrains = {}
for (const [key, edge] of Object.entries(opening.view.mapGraph.edges)) {
  edgeFacts[key] = edge
  const [from, to] = key.split('|')
  const cell = (terrain.terrainAt(to) ?? []).filter((item) => item !== 'Village')
  const crossing = terrain.crossingAt(from, to) ?? { barrier: 'none', routes: [] }
  if (!cell.length) throw new Error(`剧本 01 目的格没有地形：${to}`)
  for (const [column, ground] of Object.entries(groundColumns)) {
    for (const mobility of mobilities) {
      costs[`${column}|${mobility}|${key}`] = cost(ttwOrdinaryTerrainCost(cell, crossing, mobility, ground))
    }
  }
}
for (const hex of opening.hexIds) terrains[hex] = [...(terrain.terrainAt(hex) ?? [])]

const fixture = { version: 1, scenarioId: SCENARIO, fingerprint: opening.fingerprint,
  mobilities, columns: Object.keys(groundColumns), edges: edgeFacts, terrains, costs }
await mkdir(dirname(resolve(output)), { recursive: true })
await writeFile(resolve(output), JSON.stringify(fixture) + '\n')
console.log(`已导出 01 格边取费对照 · 格边 ${Object.keys(edgeFacts).length} 条 · ` +
  `记录 ${Object.keys(costs).length} 条 · ${resolve(output)}`)
