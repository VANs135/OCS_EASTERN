import { tryCampaignHexKey } from '../../import/hex-id.ts'
import type { TtwCampaignMapIndex } from '../../import/campaign-map-index.ts'

export type CampaignPanel = 'A' | 'B' | 'C' | 'D'
export type CampaignPlayArea = { kind: 'all-map' } | { kind: 'hex-list'; hexes: readonly string[] }
  | { kind: 'panels'; panels: readonly CampaignPanel[] }
  | { kind: 'panel-window'; panel: CampaignPanel; columns: readonly [number, number]; rows: readonly [number, number] }

const PANELS = new Set<CampaignPanel>(['A', 'B', 'C', 'D'])

/**
 * 校验作品层 `scenarios/<id>/scenario.json` 的 `playArea` 字段。
 * 读文件由宿主层（scripts/tests）完成；本模块保持纯函数，不依赖 node:fs。
 * 字段缺失或不合法返回 undefined，不在 TS 侧补默认值。
 */
export function parseCampaignPlayArea(value: unknown): CampaignPlayArea | undefined {
  if (!isRecord(value)) return undefined
  if (value.kind === 'all-map') return { kind: 'all-map' }
  if (value.kind === 'panels') {
    if (!Array.isArray(value.panels) || value.panels.length === 0) return undefined
    const panels: CampaignPanel[] = []
    for (const panel of value.panels) {
      if (!isPanel(panel) || panels.includes(panel)) return undefined
      panels.push(panel)
    }
    return { kind: 'panels', panels }
  }
  if (value.kind === 'panel-window') {
    if (!isPanel(value.panel) || !isBounds(value.columns) || !isBounds(value.rows)) return undefined
    return { kind: 'panel-window', panel: value.panel, columns: value.columns, rows: value.rows }
  }
  if (value.kind === 'hex-list') {
    if (!Array.isArray(value.hexes) || !value.hexes.every((hex) => typeof hex === 'string')) return undefined
    return { kind: 'hex-list', hexes: value.hexes }
  }
  return undefined
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function isPanel(value: unknown): value is CampaignPanel {
  return typeof value === 'string' && PANELS.has(value as CampaignPanel)
}

function isBounds(value: unknown): value is readonly [number, number] {
  return Array.isArray(value) && value.length === 2 &&
    Number.isInteger(value[0]) && Number.isInteger(value[1]) &&
    value[0] >= 1 && value[1] >= value[0] && value[1] <= 99
}

/** Apply the scenario boundary to geometric queries. Terrain and occupancy rules run separately. */
export function campaignMapInPlayArea(map: TtwCampaignMapIndex, area: CampaignPlayArea) {
  const indexedHex = (printed: string) => {
    const key = tryCampaignHexKey(printed)
    return key ? map.canonicalByHex.get(key) : undefined
  }
  function scenarioHexes() {
    if (area.kind === 'all-map') return map.onMapHexes
    if (area.kind === 'panels') {
      const panels = new Set<string>(area.panels)
      const hexes = new Set<string>()
      for (const hex of map.onMapHexes) {
        if (map.printedPanels(hex).some((panel) => panels.has(panel))) hexes.add(hex)
      }
      return hexes
    }
    if (area.kind === 'panel-window') {
      const { panel, columns, rows } = area
      const hexes = new Set<string>()
      for (let col = columns[0]; col <= columns[1]; col++) for (let row = rows[0]; row <= rows[1]; row++) {
        const hex = indexedHex(`${panel}${col}.${row}`)
        if (hex && map.onMapHexes.has(hex)) hexes.add(hex)
      }
      return hexes
    }
    return new Set(area.hexes.map((printed) => {
      const hex = indexedHex(printed)
      if (!hex || !map.onMapHexes.has(hex)) throw new Error(`Unknown on-map hex in campaign play area: ${printed}`)
      return hex
    }))
  }
  const availableHexes: ReadonlySet<string> = scenarioHexes()

  function resolveHex(printed: string) {
    const hex = indexedHex(printed)
    return hex && availableHexes.has(hex) ? hex : undefined
  }
  function neighbors(printed: string) {
    const hex = resolveHex(printed)
    return hex ? map.neighbors(hex).filter((near) => availableHexes.has(near)) : []
  }
  return {
    availableHexes,
    resolveHex,
    terrainAt(printed: string) {
      const hex = resolveHex(printed)
      return hex ? map.terrainAt(hex) : undefined
    },
    neighbors, incomingNeighbors: neighbors,
    connection(from: string, to: string) {
      const a = resolveHex(from)
      const b = resolveHex(to)
      return a && b ? map.connection(a, b) : undefined
    },
  }
}
