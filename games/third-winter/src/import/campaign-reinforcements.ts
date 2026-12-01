import type { Side } from '@ocs-eastern/series/state-types'
import type { campaignMapInPlayArea } from '../ttw/campaign/play-area.ts'
import type {
  ArrivalChannel, CampaignReinforcement, CampaignReinforcementClassification, CampaignReinforcementOperation,
  CampaignReinforcementSchedule,
} from '../ttw/campaign/reinforcement.ts'
import type { TtwCampaignMapIndex } from './campaign-map-index.ts'
import { resolveCampaignReference } from './campaign-reference.ts'
import type { CampaignAliases } from './campaign-reference.ts'
import type { Definition } from './unit-catalog.ts'
import type { BackupUnit } from './unit-backup.ts'
import { tryCampaignHexKey } from './hex-id.ts'

const channels = new Map<string, CampaignReinforcementOperation>([
  ['withdraw', { kind: 'withdraw' }],
  ['add to dead pile', { kind: 'dead-pile' }],
  ['any front hq', { kind: 'arrival', channel: { kind: 'front-hq' } }],
  ['any airbase', { kind: 'arrival', channel: { kind: 'airbase' } }],
  ['at any detrainable hex', { kind: 'arrival', channel: { kind: 'detrainable-hex' } }],
  ['rvgk 1 or 2', { kind: 'arrival', channel: { kind: 'rvgk' } }],
  ['any army or army group hq', { kind: 'arrival', channel: { kind: 'army-or-army-group-hq' } }],
  ['any army or army group hq（map a/b）', { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'AB' } }],
  ['any army or army group hq（map c/d）', { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'CD' } }],
  ['any army or army group hq (on map c or d)', { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'CD' } }],
  ...['any army or army group hq (hungarian units on maps a/b)', 'any army or army group hq（map a/b 上的匈牙利单位）',
    'any army or army group hq（map a/b 匈牙利单位）']
    .map((label): [string, CampaignReinforcementOperation] =>
      [label, { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'AB', nation: 'hungarian' } }]),
  // TTW 4.1. Operation Margarethe enters at Lvov or on the western map edge within ten hexes of it.
  ['lviv or within 10 hexes of lviv, western map edge (optional rule 4.1)',
    { kind: 'arrival', channel: { kind: 'lvov-west-edge', radius: 10 } }],
])

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

interface CampaignReinforcementDeclaration {
  row: number
  turn: number
  side: Side
  date: string
  sourceChannel: string
  kind: 'empty-group'
}

export function prepareCampaignReinforcements(
  raw: unknown,
  aliases: CampaignAliases,
  map: TtwCampaignMapIndex,
  area?: ReturnType<typeof campaignMapInPlayArea>,
) {
  if (!Array.isArray(raw)) throw new Error('Invalid campaign reinforcement rows')
  const entries: CampaignReinforcement[] = []
  const declarations: CampaignReinforcementDeclaration[] = []
  const formationHeadings: { row: number; entry: number; side: Side; turn: number; ref: string }[] = []
  const byTurn = new Map<number, Record<Side, CampaignReinforcement[]>>()
  const groupCounts = new Map<string, number>()
  for (const [index, group] of raw.entries()) {
    const row = index + 1
    if (!isRecord(group) || group.phase !== 'reinforce' || (group.side !== 'axis' && group.side !== 'soviet') ||
      typeof group.turn !== 'number' || !Number.isSafeInteger(group.turn) || group.turn < 1 ||
      typeof group.date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(group.date) ||
      (group.raw_date != null && typeof group.raw_date !== 'string') ||
      typeof group.channel !== 'string' || !group.channel.trim() || !Array.isArray(group.entries)) {
      throw new Error(`Invalid campaign reinforcement group at row ${row}`)
    }
    const { turn, side, date, channel: sourceChannel, raw_date: sourceDate } = group
    groupCounts.set(sourceChannel, (groupCounts.get(sourceChannel) ?? 0) + 1)
    const window = byTurn.get(turn) ?? { axis: [], soviet: [] }
    byTurn.set(turn, window)
    const position = { row, turn, side, date, sourceDate: sourceDate ?? null, sourceChannel } as const
    if (group.entries.length === 0) {
      // 空组不是解析失败：原文只给了到达时点或占位标题，没有算子可落。保留为声明供审计列出。
      declarations.push({ row, turn, side, date, sourceChannel, kind: 'empty-group' })
      continue
    }
    for (const [entryIndex, source] of group.entries.entries()) {
      const entry = entryIndex + 1
      if (!isRecord(source) || (source.ref !== null && (typeof source.ref !== 'string' || !source.ref.trim())) ||
        (source.note != null && typeof source.note !== 'string')) throw new Error(`Invalid campaign reinforcement entry at ${row}.${entry}`)
      if (source.ref !== null && typeof source.note === 'string' && source.note.includes('编队本级')) {
        const match = resolveCampaignReference(aliases, source.ref, side)
        if ('definition' in match && match.definition.kind === 'formation') {
          formationHeadings.push({ row, entry, side, turn, ref: source.ref })
          continue
        }
      }
      const result: CampaignReinforcement = { ...position, id: `campaign-reinforcement:${row}:${entry}`, entry,
        ref: source.ref, note: source.note ?? null,
        ...classifyEntry(source.ref, side, sourceChannel, source.entry, source.qty, aliases, map, area) }
      entries.push(result)
      window[side].push(result)
    }
  }
  const schedule: CampaignReinforcementSchedule = byTurn
  return { entries, schedule, groups: raw.length, groupCounts, formationHeadings, declarations }
}

function declaredChannel(channel: string, sourceText: string): ArrivalChannel | undefined {
  if (channel === 'variable') return { kind: 'variable', sourceText }
  const city = /^(uman|lvov|vinnitsa)$/.exec(channel)
  if (city) return { kind: 'city', city: city[1]!.toUpperCase(), sourceText }
  const either = /^([a-d]\d+\.\d+) or ([a-d]\d+\.\d+)$/.exec(channel)
  if (either) {
    return { kind: 'either-of', printedHexes: [either[1]!.toUpperCase(), either[2]!.toUpperCase()], sourceText }
  }
  if (channel.includes('east edge') && channel.includes('xx.25')) {
    const panel = /map ([a-d])/.exec(channel)?.[1]?.toUpperCase() ?? 'A'
    return { kind: 'edge-or-row', panels: [panel as 'A' | 'B' | 'C' | 'D'], edges: ['east'], row: 25,
      frontLine: channel.includes('front line'), sourceText }
  }
  return undefined
}

function classifyEntry(
  ref: string | null,
  side: Side,
  label: string,
  entryHex: unknown,
  quantity: unknown,
  aliases: CampaignAliases,
  map: TtwCampaignMapIndex,
  area?: ReturnType<typeof campaignMapInPlayArea>,
): CampaignReinforcementClassification {
  if (ref === null) return { status: 'pending', issue: 'narrative' }
  const reference = resolveCampaignReference(aliases, ref, side)
  if ('issue' in reference) return { status: 'pending', issue: reference.issue }
  let definition: Definition<BackupUnit>
  if ('family' in reference) {
    const picked = pickFamilyMember(reference.family, quantity)
    if (!picked) {
      return { status: 'pending', issue: 'family-choice', definition: reference.family.map(({ key }) => key).join(',') }
    }
    definition = picked
  } else definition = reference.definition
  const identity = { definition: definition.key, counterKind: definition.kind }
  const channel = label.trim().toLowerCase()
  if (identity.counterKind === 'marker') {
    // 标记按原文渠道落位：available 由玩家在需要时放置；其余沿用同组渠道的合法落点集。
    if (channel === 'available') {
      return { ...identity, status: 'classified', operation: { kind: 'marker', placement: 'available', sourceText: label } }
    }
    const declaredForMarker = declaredChannel(channel, label)
    if (declaredForMarker) return { ...identity, status: 'classified', operation: { kind: 'arrival', channel: declaredForMarker } }
    const known = channels.get(channel)
    if (known) return { ...identity, status: 'classified', operation: known }
    return { ...identity, status: 'pending', issue: 'marker' }
  }

  // 04 等剧本把落位写进渠道名：`at specified hex A62.20`。格号即印刷坐标，语义同 fixed-hex。
  const specifiedHex = /^at specified hex ([a-d]\d+\.\d+)$/.exec(channel)?.[1]?.toUpperCase()
  if (channel === 'kherson d14.03' || channel === 'reinforce hex' || specifiedHex) {
    const printedHex = specifiedHex ?? (channel === 'kherson d14.03' ? 'D14.03' : typeof entryHex === 'string' ? entryHex : '')
    const key = tryCampaignHexKey(printedHex)
    const hex = key && map.canonicalByHex.get(key)
    if (!hex || !map.onMapHexes.has(hex)) return { ...identity, status: 'pending', issue: 'missing-entry-hex' }
    if (area && !area.availableHexes.has(hex)) return { ...identity, status: 'pending', issue: 'outside-scenario' }
    return { ...identity, status: 'classified', operation: { kind: 'arrival', channel: { kind: 'fixed-hex', hex, printedHex } } }
  }
  const declared = declaredChannel(channel, label)
  if (declared) return { ...identity, status: 'classified', operation: { kind: 'arrival', channel: declared } }
  const operation = channels.get(channel)
  if (!operation) return { ...identity, status: 'pending', issue: 'unclassified-channel' }
  return { ...identity, status: 'classified', operation: scopedOperation(operation, definition.source.nation) }
}

/** 同族按面值（名称末尾数字）挑一个；未指明或对不上时返回 undefined，交给玩家选择。 */
export function pickFamilyMember(
  definitions: readonly Definition<BackupUnit>[], quantity: unknown,
): Definition<BackupUnit> | undefined {
  if (definitions.length === 1) return definitions[0]
  const qty = typeof quantity === 'number' ? quantity
    : typeof quantity === 'string' && /^\d+$/.test(quantity) ? Number(quantity) : null
  if (qty === null) return undefined
  const matches = definitions.filter(({ source }) => faceValue(source.name)?.includes(qty) ?? false)
  return matches.length === 1 ? matches[0] : undefined
}

/** 从名称末尾读面值：`Supply Point 4` → [4]；`Supply Point 15/10` → [15,10]。 */
function faceValue(name: string): number[] | null {
  const match = /(\d+)(?:\/(\d+))?\s*$/.exec(name)
  if (!match) return null
  return match[2] === undefined ? [Number(match[1])] : [Number(match[1]), Number(match[2])]
}

/** TTW 2.1b and 2.5c. The Hungarian entry restriction of a mixed group binds only its Hungarian units. */
function scopedOperation(
  operation: CampaignReinforcementOperation, nation: string | undefined,
): CampaignReinforcementOperation {
  if (operation.kind === 'arrival' && operation.channel.kind === 'army-or-army-group-hq' &&
    operation.channel.nation === 'hungarian' && nation !== undefined && nation !== 'Hun') {
    return { kind: 'arrival', channel: { kind: 'army-or-army-group-hq' } }
  }
  return operation
}
