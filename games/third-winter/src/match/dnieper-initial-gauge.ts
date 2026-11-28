// TTW S01 p.1 Soviet Railheads / Wrong Gauge Markers。
// 从书明苏军铁路入口追踪到端头，书明德轨按具体边截断，格号先经地图库归一化。
import { edgeKey } from '@ocs-eastern/series/ground-map'
import type { CampaignGroundMap } from './campaign-ground-position.ts'
import type { CampaignRailNetwork } from './campaign-rail-network.ts'
import type { TtwRailGauge } from '../ttw/campaign/rail-gauge.ts'
import {
  dnieperBroadRailLinks, dnieperGermanRailLines, dnieperSovietRailEntries,
  dnieperSovietRailheads, dnieperStandardRailCuts, dnieperWrongGaugePoints,
} from '../ttw/campaign/dnieper-rail-setup.ts'

export interface DnieperRailSource {
  map: CampaignGroundMap & { availableHexes?: ReadonlySet<string> }
  railAt(from: string, to: string): string | boolean | undefined
}

export interface DnieperRailhead { side: 'axis' | 'soviet'; hex: string }

export function dnieperInitialRailGauge(input: DnieperRailSource): Record<string, TtwRailGauge> {
  const map = input.map
  const resolve = (hex: string) => map.resolveHex(hex) ?? hex
  const railEdges = new Set<string>()
  for (const from of map.availableHexes ?? []) {
    for (const to of map.neighbors(from)) if (input.railAt(from, to)) railEdges.add(edgeKey(from, to))
  }
  if (!railEdges.size) throw new Error('Scenario 01 has no on-map railway')

  const railheads = new Set<string>(dnieperSovietRailheads.map(resolve))
  const pointBoundaries = new Set<string>(dnieperWrongGaugePoints.map(resolve))
  const standard = new Set(dnieperStandardRailCuts.map(([a, b]) => edgeKey(resolve(a), resolve(b))))
  for (const line of dnieperGermanRailLines) {
    for (let index = 1; index < line.length; index++) {
      const a = resolve(line[index - 1]!)
      const b = resolve(line[index]!)
      const key = edgeKey(a, b)
      if (!railEdges.has(key)) throw new Error('TTW S01 p.1 German railway is missing: ' + a + ' to ' + b)
      standard.add(key)
    }
  }
  const broad = new Set<string>()
  const visited = new Set<string>()
  const pending: string[] = []
  for (const raw of dnieperSovietRailEntries) {
    const hex = map.resolveHex(raw)
    if (!hex || !map.neighbors(hex).some((next) => railEdges.has(edgeKey(hex, next))) || visited.has(hex)) continue
    visited.add(hex)
    pending.push(hex)
  }
  if (!pending.length) throw new Error('Scenario 01 has no Soviet rail edge entry')

  for (let index = 0; index < pending.length; index++) {
    const at = pending[index]!
    if (railheads.has(at) || pointBoundaries.has(at)) continue
    for (const next of map.neighbors(at)) {
      // TTW S01：沿用同图幅的初始追踪边界，避免跨缝绕过书明端头。
      if (at[0] !== next[0]) continue
      const key = edgeKey(at, next)
      if (!railEdges.has(key) || standard.has(key) || broad.has(key)) continue
      broad.add(key)
      if (railheads.has(next) || pointBoundaries.has(next) || visited.has(next)) continue
      visited.add(next)
      pending.push(next)
    }
  }
  // TTW S01 p.1：两个 Railhead 之间的书明宽轨线也逐边写入。
  for (const line of dnieperBroadRailLinks) {
    for (let index = 1; index < line.length; index++) {
      const a = resolve(line[index - 1]!)
      const b = resolve(line[index]!)
      const key = edgeKey(a, b)
      if (!railEdges.has(key) || standard.has(key)) {
        throw new Error('TTW S01 p.1 Soviet railway is missing or conflicts with German gauge: ' + a + ' to ' + b)
      }
      broad.add(key)
    }
  }
  const result: Record<string, TtwRailGauge> = {}
  for (const key of railEdges) result[key] = broad.has(key) ? 'broad' : 'standard'
  return result
}

export function dnieperRailNetwork(input: DnieperRailSource, railheads: readonly DnieperRailhead[]): CampaignRailNetwork {
  const gauges = dnieperInitialRailGauge(input)
  return {
    edge(from, to) {
      const a = input.map.resolveHex(from)
      const b = input.map.resolveHex(to)
      if (!a || !b) return undefined
      const gauge = gauges[edgeKey(a, b)]
      return gauge ? { gauge, multiTrack: input.railAt(a, b) === 'double' } : undefined
    },
    initialGaugeJunctions: railheads.map(({ hex }) => input.map.resolveHex(hex) ?? hex),
  }
}
