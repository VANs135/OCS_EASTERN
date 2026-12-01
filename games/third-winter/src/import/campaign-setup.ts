import type { Side } from '@ocs-eastern/series/state-types'
import type { campaignMapInPlayArea } from '../ttw/campaign/play-area.ts'
import type { TtwCampaignMapIndex } from './campaign-map-index.ts'
import { resolveCampaignReference } from './campaign-reference.ts'
import type { CampaignAliases, CampaignReferenceIssue } from './campaign-reference.ts'
import { campaignHexKey } from './hex-id.ts'
import type { BackupUnit } from './unit-backup.ts'
import type { Definition } from './unit-catalog.ts'

type PlayableMap = ReturnType<typeof campaignMapInPlayArea>
type HexIssue = 'missing-hex' | 'outside-scenario'

function resolveLocation(printed: string | null, map: TtwCampaignMapIndex, area?: PlayableMap):
  { hex: string } | { issue: HexIssue } {
  if (!printed || !/^[A-D]\d+\.\d+$/.test(printed)) return { issue: 'missing-hex' }
  const hex = map.canonicalByHex.get(campaignHexKey(printed))
  if (!hex || !map.onMapHexes.has(hex)) return { issue: 'missing-hex' }
  if (area && !area.availableHexes.has(hex)) return { issue: 'outside-scenario' }
  return { hex }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function readSide(value: unknown, at: string): Side {
  if (value !== 'axis' && value !== 'soviet') throw new Error(`Invalid campaign setup side at ${at}`)
  return value
}

interface SetupCounter {
  id: string
  row: number
  side: Side
  ref: string
  hex: string
  printedHex: string
  definition: string
  kind: Definition<BackupUnit>['kind']
  face: string | null
  stepsLost?: number
}

/**
 * 解析初设 `src` 里的减员写法。原文有三种合法形态：
 * - `(359, -2 steps)` 单算子减 N；
 * - `(68, 254; both -3 steps)` 括号内都减 N；
 * - `(248, 267; one is -1 step)` 括号内择一减 N，属于玩家初设选择，不再判为解析失败。
 * 其余含减员字样但无法归一的写法才记 `ambiguous-loss-source`。
 */
function lossFromSource(source: unknown): { stepsLost?: number; choiceSteps?: number; issue?: 'ambiguous-loss-source' } {
  if (typeof source !== 'string' || !/-\s*\d+\s*steps?\b/i.test(source)) return {}
  const text = source.trim()
  const strict = /^[^()]+\([^();]+;\s*-\s*(\d+)\s*steps?\s*\)$/i.exec(text)
  if (strict) return { stepsLost: Number(strict[1]) }
  const single = /^[^()]+\(\s*\d+[^();]*,\s*-\s*(\d+)\s*steps?\s*\)$/i.exec(text)
  if (single) return { stepsLost: Number(single[1]) }
  const both = /^[^()]+\([^();]+;\s*both\s*-\s*(\d+)\s*steps?\s*\)$/i.exec(text)
  if (both) return { stepsLost: Number(both[1]) }
  const one = /^[^()]+\([^();]+;\s*one\s+is\s*-\s*(\d+)\s*steps?\s*\)$/i.exec(text)
  if (one) return { choiceSteps: Number(one[1]) }
  return { issue: 'ambiguous-loss-source' as const }
}

function readLoss(entry: Record<string, unknown>): { stepsLost?: number; choiceSteps?: number; issue?: string } {
  if (entry.steps_lost === undefined) return lossFromSource(entry.src)
  const stepsLost = entry.steps_lost
  return typeof stepsLost === 'number' && Number.isSafeInteger(stepsLost) && stepsLost > 0 ? { stepsLost }
    : stepsLost === 0 ? {} : { issue: 'invalid-explicit-loss' }
}

/** Prepare known placements and retain pending setup actions. A prepared list alone cannot open a match. */
/** 初设遇到别名族：按行内 count/qty 对名称末尾面值挑一个；对不上则交给玩家。 */
function pickFamilyByCount(
  definitions: readonly Definition<BackupUnit>[], entry: unknown,
): Definition<BackupUnit> | undefined {
  if (definitions.length === 1) return definitions[0]
  const raw = isRecord(entry) ? entry.count ?? entry.qty : undefined
  const qty = typeof raw === 'number' ? raw : typeof raw === 'string' && /^\d+$/.test(raw) ? Number(raw) : null
  if (qty === null) return undefined
  const matches = definitions.filter(({ source }) => faceValueOf(source.name)?.includes(qty) ?? false)
  return matches.length === 1 ? matches[0] : undefined
}

function faceValueOf(name: string): number[] | null {
  const match = /(\d+)(?:\/(\d+))?\s*$/.exec(name)
  if (!match) return null
  return match[2] === undefined ? [Number(match[1])] : [Number(match[1]), Number(match[2])]
}

export function prepareCampaignSetup(raw: unknown, aliases: CampaignAliases, map: TtwCampaignMapIndex, area?: PlayableMap,
  lossChoices?: Readonly<Record<string, number>>) {
  if (!isRecord(raw) || !Array.isArray(raw.units) || (raw.random_draws !== undefined && !Array.isArray(raw.random_draws)) ||
    (raw.markers !== undefined && !Array.isArray(raw.markers))) {
    throw new Error('Invalid campaign setup rows')
  }
  const unitRows = raw.units
  const counters: SetupCounter[] = []
  const initialHedgehogs: { hex: string; side: Side; level: 1 | 2 }[] = []
  const unresolvedHedgehogs: { row: number; ref: string; printedHex: string | null; issue: HexIssue | 'invalid-hedgehog-level' | 'invalid-hedgehog-count' }[] = []
  const pendingMarkerRows: { row: number; side: Side; ref: string; printedHex: string | null; lossHint?: number }[] = []
  const formationHeadings: { row: number; side: Side; ref: string }[] = []
  const unresolvedSetup: { row: number; side: Side; ref: string; issue: CampaignReferenceIssue | 'family-choice' }[] = []
  const missingSetupHexes: { row: number; ref: string; hex: string | null }[] = []
  const outsideSetupArea: typeof missingSetupHexes = []
  const unresolvedLosses: { row: number; ref: string; issue: string }[] = []
  // 同一 `src` 的括号可能含多个单位；`one is -N step` 需要玩家选其中一个减员。
  // 若同组已有显式 `steps_lost`，视为选择已落在该行，其余同组单位不再减员。
  const pendingLossChoices: { id: string; source: string; steps: number;
    candidates: { row: number; ref: string; hex: string | null }[] }[] = []
  const srcRows = new Map<string, number[]>()
  const explicitLossSources = new Set<string>()
  for (const [index, entry] of raw.units.entries()) {
    if (!isRecord(entry) || typeof entry.src !== 'string') continue
    const rows = srcRows.get(entry.src) ?? []
    rows.push(index + 1)
    srcRows.set(entry.src, rows)
    if (entry.steps_lost !== undefined) explicitLossSources.add(entry.src)
  }
  let resolvedNonMarkers = 0
  for (const [index, entry] of raw.units.entries()) {
    const row = index + 1
    if (!isRecord(entry) || typeof entry.ref !== 'string' || !entry.ref.trim() ||
      (entry.face != null && typeof entry.face !== 'string')) throw new Error(`Invalid campaign setup row ${row}`)
    const { ref } = entry
    const side = readSide(entry.side, `row ${row}`)
    const at = entry.at
    const printedHex = isRecord(at) ? `${at.map}${at.col}.${at.row}` : null
    const location = resolveLocation(printedHex, map, area)
    if ('issue' in location) (location.issue === 'missing-hex' ? missingSetupHexes : outsideSetupArea).push({ row, ref, hex: printedHex })
    const reference = resolveCampaignReference(aliases, ref, side)
    if ('issue' in reference) {
      unresolvedSetup.push({ row, ref, side, issue: reference.issue })
      continue
    }
    let definition: Definition<BackupUnit>
    if ('family' in reference) {
      const picked = pickFamilyByCount(reference.family, entry)
      if (!picked) {
        unresolvedSetup.push({ row, ref, side, issue: 'family-choice' })
        continue
      }
      definition = picked
    } else definition = reference.definition
    if (definition.kind === 'formation' && typeof entry.note === 'string' && entry.note.includes('编队本级')) {
      formationHeadings.push({ row, side, ref })
      continue
    }
    const loss = readLoss(entry)
    let stepsLost = loss.stepsLost
    let lossIssue = loss.issue
    let pendingChoice = false
    if (loss.choiceSteps !== undefined) {
      const source = typeof entry.src === 'string' ? entry.src : ''
      if (explicitLossSources.has(source)) {
        // 同组已有显式减员，选择已落在别的行；本行保持满员。
        stepsLost = undefined
      } else {
        const groupRows = (srcRows.get(source) ?? [row]).slice().sort((left, right) => left - right)
        const choiceId = `campaign-loss:${groupRows[0]}`
        const chosen = lossChoices?.[choiceId]
        if (chosen === row) stepsLost = loss.choiceSteps
        else if (chosen !== undefined) stepsLost = undefined
        else {
          pendingChoice = true
          if (!pendingLossChoices.some(({ id }) => id === choiceId)) {
            pendingLossChoices.push({ id: choiceId, source, steps: loss.choiceSteps,
              candidates: groupRows.map((candidateRow) => {
                const candidate = unitRows[candidateRow - 1]
                const at = isRecord(candidate) ? candidate.at : undefined
                return { row: candidateRow, ref: isRecord(candidate) ? String(candidate.ref) : '',
                  hex: isRecord(at) ? `${at.map}${at.col}.${at.row}` : null }
              }) })
          }
        }
      }
    }
    if (definition.kind === 'marker') {
      pendingMarkerRows.push({ row, ref, side, printedHex, ...(stepsLost ? { lossHint: stepsLost } : {}) })
      continue
    }
    resolvedNonMarkers++
    const capacity = definition.source.re
    const effectiveIssue = pendingChoice ? 'pending-loss-choice'
      : lossIssue ?? (stepsLost !== undefined &&
        (definition.kind !== 'land' || typeof capacity !== 'number' || stepsLost >= capacity) ? 'invalid-loss-capacity' : undefined)
    if (effectiveIssue && effectiveIssue !== 'pending-loss-choice') unresolvedLosses.push({ row, ref, issue: effectiveIssue })
    if ('issue' in location || effectiveIssue || !printedHex) continue
    counters.push({ id: `campaign-setup:${row}`, row, side, ref, printedHex, hex: location.hex,
      definition: definition.key, kind: definition.kind, face: entry.face ?? null,
      ...(stepsLost === undefined ? {} : { stepsLost }) })
  }

  for (const [index, entry] of (raw.markers ?? []).entries()) {
    const row = index + 1
    if (!isRecord(entry) || typeof entry.ref !== 'string' || !entry.ref.trim()) {
      throw new Error(`Invalid campaign setup marker ${row}`)
    }
    const hedgehog = /^hedgehog\s+(\d+)$/i.exec(entry.ref.trim())
    if (!hedgehog) continue
    const side = readSide(entry.side, `marker ${row}`)
    const at = entry.at
    const printedHex = isRecord(at) ? `${at.map}${at.col}.${at.row}` : null
    const location = resolveLocation(printedHex, map, area)
    const level = Number(hedgehog[1])
    const count = entry.count ?? 1
    if ('issue' in location) {
      unresolvedHedgehogs.push({ row, ref: entry.ref, printedHex, issue: location.issue })
      continue
    }
    if (level !== 1 && level !== 2) {
      unresolvedHedgehogs.push({ row, ref: entry.ref, printedHex, issue: 'invalid-hedgehog-level' })
      continue
    }
    if (count !== 1) {
      unresolvedHedgehogs.push({ row, ref: entry.ref, printedHex, issue: 'invalid-hedgehog-count' })
      continue
    }
    initialHedgehogs.push({ hex: location.hex, side, level })
  }

  const drawOrders: { row: number; side: Side; pool: string; hex: string; count?: number }[] = []
  const unresolvedDraws: { row: number; hex: string; pool: string; issue: HexIssue }[] = []
  for (const [index, entry] of (raw.random_draws ?? []).entries()) {
    const row = index + 1
    if (!isRecord(entry) || typeof entry.hex !== 'string' || typeof entry.pool !== 'string' || !entry.pool.trim()) {
      throw new Error(`Invalid campaign setup draw ${row}`)
    }
    const { pool, hex } = entry
    const count = entry.count
    if (count !== undefined && (typeof count !== 'number' || !Number.isSafeInteger(count) || count < 1)) throw new Error(`Invalid setup draw count at ${row}`)
    const side = readSide(entry.side, `draw ${row}`)
    const location = resolveLocation(hex, map, area)
    if ('issue' in location) unresolvedDraws.push({ row, pool, hex, issue: location.issue })
    else drawOrders.push({ row, pool, hex: location.hex, side, ...(count === undefined ? {} : { count }) })
  }
  return {
    total: raw.units.length, resolvedNonMarkers, counters, pendingMarkerRows, unresolvedSetup, unresolvedLosses,
    pendingLossChoices, missingSetupHexes, outsideSetupArea, drawOrders, unresolvedDraws, formationHeadings,
    initialHedgehogs, unresolvedHedgehogs,
  }
}
