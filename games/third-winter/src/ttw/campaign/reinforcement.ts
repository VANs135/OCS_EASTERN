import type { Side } from '@ocs-eastern/series/state-types'
import type { Phase } from '@ocs-eastern/series/turn'
import type { CampaignReferenceIssue } from '../../import/campaign-reference.ts'
import type { CatalogKind } from '../../import/unit-catalog.ts'

export type ArrivalChannel =
  | { kind: 'army-or-army-group-hq'; panels?: 'AB' | 'CD'; nation?: 'hungarian' }
  | { kind: 'front-hq' | 'airbase' | 'detrainable-hex' | 'rvgk' }
  | { kind: 'fixed-hex'; hex: string; printedHex: string }
  /** TTW 4.1. The 58th Panzer Corps option enters at Lvov or on the western map edge within the given hexes of it. */
  | { kind: 'lvov-west-edge'; radius: number }
  // 规则驱动的入场通道：只声明类型与参数，合法落点集在进场时由地图/规则计算，玩家在其中选择。
  // 只有原文印了明确坐标的才用 fixed-hex。sourceText 保留原文渠道名，作为规则依据。
  | { kind: 'city'; city: string; sourceText: string }
  | { kind: 'either-of'; printedHexes: readonly string[]; sourceText: string }
  | { kind: 'edge-or-row'; panels: readonly ('A' | 'B' | 'C' | 'D')[]; edges: readonly ('east' | 'west' | 'north' | 'south')[];
      row: number | null; frontLine: boolean; sourceText: string }
  | { kind: 'variable'; sourceText: string }

export type CampaignReinforcementOperation =
  | { kind: 'arrival'; channel: ArrivalChannel }
  | { kind: 'withdraw' | 'dead-pile' }
  | { kind: 'marker'; placement: 'available'; sourceText: string }

interface ReinforcementSource {
  id: string
  row: number
  entry: number | null
  side: Side
  turn: number
  date: string
  sourceDate: string | null
  sourceChannel: string
  ref: string | null
  note: string | null
}

type ReinforcementIssue = CampaignReferenceIssue | 'empty-group' | 'marker' | 'narrative' | 'unclassified-channel' |
  'missing-entry-hex' | 'outside-scenario' | 'family-choice'

export type CampaignReinforcementClassification =
  | { status: 'classified'; operation: CampaignReinforcementOperation; definition: string; counterKind: CatalogKind }
  | { status: 'pending'; issue: ReinforcementIssue; definition?: string; counterKind?: CatalogKind }

export type CampaignReinforcement = ReinforcementSource & CampaignReinforcementClassification

export type CampaignReinforcementSchedule = ReadonlyMap<number, Readonly<Record<Side, readonly CampaignReinforcement[]>>>

/** Reads the phasing player's orders for the current window. Classification does not apply an order. */
export function campaignReinforcementWindow(
  schedule: CampaignReinforcementSchedule,
  cursor: { turn: number; phasing: Side; phase: Phase },
): readonly CampaignReinforcement[] {
  return cursor.phase === 'reinforcement' ? schedule.get(cursor.turn)?.[cursor.phasing] ?? [] : []
}
