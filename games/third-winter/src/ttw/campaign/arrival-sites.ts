import { airbaseActiveCapacity } from '@ocs-eastern/series/airbase'
import type { Side } from '@ocs-eastern/series/state-types'
import type { TtwCampaignMapIndex } from '../../import/campaign-map-index.ts'
import type { ArrivalChannel, CampaignReinforcementOperation } from './reinforcement.ts'

interface Site { hex: string; side: Side }

export type CampaignArrivalSite =
  | (Site & { kind: 'army-hq' | 'army-group-hq'; detrainable: boolean })
  | (Site & { kind: 'front-hq' })
  | (Site & { kind: 'airbase'; inTrace: boolean; level: number })

type Arrival = Extract<CampaignReinforcementOperation, { kind: 'arrival' }>

/** 可玩区的最小投影；campaignMapInPlayArea 的返回值结构上满足它。 */
export interface CampaignArrivalArea {
  availableHexes: ReadonlySet<string>
  resolveHex(printed: string): string | undefined
}

export function supportsCampaignArrival({ channel }: Arrival) {
  return channel.kind === 'fixed-hex' || channel.kind === 'airbase' || channel.kind === 'front-hq' ||
    (channel.kind === 'army-or-army-group-hq' && !channel.panels && !channel.nation) ||
    channel.kind === 'city' || channel.kind === 'either-of' || channel.kind === 'edge-or-row'
}

/**
 * 规则驱动通道的合法落点候选集。只按地图与可玩区求出「可以进场」的格；
 * 敌占、堆叠、补给追溯、前线裁剪等动态条件由调用方在进场时再筛。
 * `variable` 依赖剧本的变量表，未建模时返回 undefined。
 */
export function campaignRuleArrivalHexes(
  channel: ArrivalChannel, map: TtwCampaignMapIndex, area: CampaignArrivalArea,
): ReadonlySet<string> | undefined {
  if (channel.kind === 'city') {
    const site = map.cities.find(({ city }) => city.toLowerCase() === channel.city.toLowerCase())
    if (!site) return undefined
    return new Set(site.hexes.filter((hex) => area.availableHexes.has(hex)))
  }
  if (channel.kind === 'either-of') {
    const hexes = new Set<string>()
    for (const printed of channel.printedHexes) {
      const hex = area.resolveHex(printed)
      if (hex) hexes.add(hex)
    }
    return hexes
  }
  if (channel.kind === 'edge-or-row') {
    const panels = new Set<string>(channel.panels)
    const hexes = new Set<string>()
    for (const hex of area.availableHexes) {
      if (!panels.has(hex.charAt(0))) continue
      if (channel.row !== null && Number(hex.split('.')[1]) === channel.row) hexes.add(hex)
    }
    // 图缘路铁格：openEdges 是离开地图的路铁边；方向与前线裁剪由调用方在进场时判定。
    for (const edge of map.openEdges) {
      if (panels.has(edge.hex.charAt(0)) && area.availableHexes.has(edge.hex) && (edge.road || edge.rail)) {
        hexes.add(edge.hex)
      }
    }
    return hexes
  }
  return undefined
}

/** TTW 2.1b and 3.1b. The caller filters to open hexes within the scenario boundary. */
export function campaignArrivalCandidates({ channel }: Arrival, side: Side, aircraft: boolean,
  sites: readonly CampaignArrivalSite[], context?: { map: TtwCampaignMapIndex; area: CampaignArrivalArea }) {
  const choices = new Map<string, number>()
  if (channel.kind === 'airbase' && aircraft) {
    for (const site of sites) if (site.side === side && site.kind === 'airbase' && site.inTrace &&
      Number.isSafeInteger(site.level) && site.level >= 0 && site.level <= 3) {
      choices.set(site.hex, airbaseActiveCapacity(site.level))
    }
  }
  if (aircraft) return choices
  if (context) {
    const ruleHexes = campaignRuleArrivalHexes(channel, context.map, context.area)
    if (ruleHexes) {
      for (const hex of ruleHexes) choices.set(hex, Infinity)
      return choices
    }
  }
  if (channel.kind === 'fixed-hex') choices.set(channel.hex, Infinity)
  for (const site of sites) {
    if (site.side !== side) continue
    if ((channel.kind === 'front-hq' && side === 'soviet' && site.kind === 'front-hq') ||
      (channel.kind === 'army-or-army-group-hq' && side === 'axis' && !channel.panels && !channel.nation &&
        (site.kind === 'army-hq' || site.kind === 'army-group-hq') && site.detrainable)) choices.set(site.hex, Infinity)
  }
  return choices
}
