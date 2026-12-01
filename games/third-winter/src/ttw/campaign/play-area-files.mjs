import { readFileSync } from 'node:fs'
import { parseCampaignPlayArea } from './play-area.ts'

export { campaignMapInPlayArea } from './play-area.ts'

// 宿主层读取：作品层 `scenarios/<id>/scenario.json` 的 `playArea` 是唯一声明源。
// 纯校验在 play-area.ts，这里只负责读文件；缺失或不合法返回 undefined，不补默认值。
const SCENARIO_ROOT = new URL('../../../scenarios/', import.meta.url)
const SCENARIO_ID = /^0[1-9]-[a-z0-9-]+$/
const declaredAreas = new Map()

export function ttwCampaignPlayArea(scenarioId) {
  if (declaredAreas.has(scenarioId)) return declaredAreas.get(scenarioId)
  const area = SCENARIO_ID.test(scenarioId) ? readDeclaredArea(scenarioId) : undefined
  declaredAreas.set(scenarioId, area)
  return area
}

function readDeclaredArea(scenarioId) {
  try {
    const text = readFileSync(new URL(`${scenarioId}/scenario.json`, SCENARIO_ROOT), 'utf8')
    const manifest = JSON.parse(text.replace(/^\uFEFF/, ''))
    return parseCampaignPlayArea(manifest?.playArea)
  } catch {
    return undefined
  }
}
