// 02–07 剧本补给源适配器：读取数据包的 supply-sources.json，按生效日期返回双方图缘补给源。
// 数据仍由 data/scenario-pack 提供；本模块只做日期换手与去重，不复制初设或格号数据。
import type { Side } from '@ocs-eastern/series/state-types'

export interface ScenarioSupplySource {
  readonly kind: string
  readonly rule?: string
  readonly panel?: string
  readonly edges?: readonly string[]
  readonly hexes: readonly string[]
}

export interface ScenarioSupplySide {
  readonly hexes: readonly string[]
  readonly sources?: readonly ScenarioSupplySource[]
}

export interface ScenarioSupplyTransfer {
  readonly date: string
  readonly from: Side
  readonly to: Side
  readonly rule?: string
  readonly hexes: readonly string[]
}

export interface ScenarioSupplyEntry {
  readonly schema: string
  readonly scenarioId: string
  readonly number?: number
  readonly panels: readonly string[]
  readonly start?: string
  readonly sides: Readonly<Record<Side, ScenarioSupplySide>>
  readonly transfers?: readonly ScenarioSupplyTransfer[]
  readonly initial?: Readonly<Record<Side, readonly string[]>>
}

export interface ScenarioSupplyFacts {
  /** ISO 日期；缺省用数据包的 start。 */
  readonly date?: string
}

export type ScenarioSupplyAdapter = (
  entry: ScenarioSupplyEntry,
  facts?: ScenarioSupplyFacts,
) => Readonly<Record<Side, readonly string[]>>

function parseHex(hex: string) {
  const match = /^([A-D])(\d{1,3})\.(\d{1,2})$/.exec(hex)
  return match ? { panel: match[1]!, col: Number(match[2]), row: Number(match[3]) } : undefined
}

function compareHex(left: string, right: string) {
  const a = parseHex(left)
  const b = parseHex(right)
  if (!a || !b) return left.localeCompare(right)
  return a.panel.localeCompare(b.panel) || a.col - b.col || a.row - b.row
}

function sorted(values: Iterable<string>) {
  return [...new Set(values)].sort(compareHex)
}

/** D 图南缘的派生格只在数据包已列出该图缘时参与换手。 */
function dSouthHexes(entry: ScenarioSupplyEntry) {
  const source = entry.sides.axis.sources?.find((item) =>
    item.kind === 'map-edge' && item.panel === 'D' && item.edges?.includes('south'))
  return source?.hexes ?? []
}

/** TTW SR §2.1a / §3.1a 的日期换手；按剧本实际图幅裁剪，不把外图格带进来。 */
function ruleTransfers(entry: ScenarioSupplyEntry): ScenarioSupplyTransfer[] {
  const panels = new Set(entry.panels)
  const transfers: ScenarioSupplyTransfer[] = []
  if (panels.has('B')) {
    transfers.push({ date: '1943-10-08', from: 'axis', to: 'soviet', rule: 'TTW SR §3.1a', hexes: ['B2.35'] })
  }
  if (panels.has('A')) {
    transfers.push(
      { date: '1944-01-01', from: 'axis', to: 'soviet', rule: 'TTW SR §2.1a/§3.1a', hexes: ['A50.34', 'A50.35'] },
      { date: '1944-02-05', from: 'axis', to: 'soviet', rule: 'TTW SR §2.1a/§3.1a', hexes: ['A25.35', 'A38.35', 'A42.35'] },
    )
  }
  if (panels.has('D')) {
    const hexes = dSouthHexes(entry)
    if (hexes.length) {
      transfers.push({ date: '1944-01-08', from: 'axis', to: 'soviet', rule: 'TTW SR §2.1a/§3.1a', hexes })
    }
  }
  return transfers
}

export function scenarioSupplySources(entry: ScenarioSupplyEntry, facts: ScenarioSupplyFacts = {}) {
  if (entry.schema !== 'ttw-scenario-supply-sources-v1') throw new Error(`Unexpected supply schema: ${entry.schema}`)
  const date = facts.date ?? entry.start
  if (!date || !/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new Error(`Invalid supply date: ${date}`)
  const panels = new Set(entry.panels)
  const sources = {
    axis: new Set(entry.sides.axis.hexes),
    soviet: new Set(entry.sides.soviet.hexes),
  }
  const transfers = [...(entry.transfers ?? []), ...ruleTransfers(entry)]
    .sort((left, right) => left.date.localeCompare(right.date))
  for (const transfer of transfers) {
    if (transfer.date > date) continue
    for (const hex of transfer.hexes) {
      if (!panels.has(hex[0]!)) continue
      sources[transfer.from].delete(hex)
      sources[transfer.to].add(hex)
    }
  }
  return { axis: sorted(sources.axis), soviet: sorted(sources.soviet) }
}

/** 直接接到 `CampaignTurnContext.edgeSupplySourcesForTurn` 的入口。 */
export function scenarioSupplySourcesForTurn(entry: ScenarioSupplyEntry,
  dateOfTurn: (turn: number) => string) {
  return (turn: number) => scenarioSupplySources(entry, { date: dateOfTurn(turn) })
}

export const TTW_SCENARIO_SUPPLY_ADAPTERS: Readonly<Record<string, ScenarioSupplyAdapter>> = {
  '02-gotterdammerung': scenarioSupplySources,
  '03-red-thunder': scenarioSupplySources,
  '04-mansteins-fire-brigade': scenarioSupplySources,
  '05-ii-ss-pz-corps-strike': scenarioSupplySources,
  '06-rumanian-finish': scenarioSupplySources,
  '07-hubes-pocket': scenarioSupplySources,
}
