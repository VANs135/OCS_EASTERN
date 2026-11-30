import type { Side } from '@ocs-eastern/series/state-types'
import { HEDGEHOG_STANDARD_MAX_LEVEL, hedgehogNextLevel, hedgehogWorkRefusal,
  hedgehogWorkTokenCost } from '@ocs-eastern/series/hedgehog-work'
import { scorpionHexId } from '../import/hex-id.ts'
import { scorpionCanEngineerAt, scorpionStationaryCombatWorker } from './scorpion-engineering.ts'
import type { ScorpionInPlay } from './scorpion-session.ts'
import type { ScorpionSetupAssets } from './scorpion-setup.ts'
import { scorpionSpPayment, totalTokens } from './scorpion-sp-payment.ts'
import type { SupplyPayment } from './scorpion-sp-payment.ts'
import type { SupplyRailBoard } from './scorpion-supply-position.ts'

export interface ScorpionHedgehog {
  side: Side
  level: 1 | 2
}

export type HedgehogWork = { type: 'work-hedgehog'; operation: 'build' | 'reduce'; hex: string;
  unitIds: readonly string[]; payments?: readonly SupplyPayment[] }

export function scorpionHedgehogLevel(state: Readonly<ScorpionInPlay>, hex: string, fallback?: (hex: string) => number): number {
  if (state.hedgehogs && Object.hasOwn(state.hedgehogs, hex)) return state.hedgehogs[hex]?.level ?? 0
  return fallback?.(hex) ?? 0
}

/** OCS 13.8d, 16.0b–c and TTW 1.1b. */
export function workScorpionHedgehog(state: Readonly<ScorpionInPlay>, side: Side, action: HedgehogWork,
  { map }: ScorpionSetupAssets, rail?: SupplyRailBoard, fallback?: (hex: string) => number): ScorpionInPlay {
  if (state.cursor.phase !== 'movement' || state.cursor.phasing !== side) {
    throw new Error('Hedgehog work is available in your Movement Phase')
  }
  const { operation, unitIds, payments = [] } = action
  const hex = scorpionHexId(action.hex)
  const current = state.hedgehogs?.[hex]
  const level = scorpionHedgehogLevel(state, hex, fallback)
  const building = operation === 'build'
  const enemyInHex = Object.values(state.units).some((unit) => unit.side !== side && unit.hex === hex)
  const log = building ? state.hedgehogBuiltAt : state.hedgehogReducedAt
  // OCS 16.0a/b/c：等级上限、占格敌情、归属与"每格每回合只变一级"由通规判定。
  const refusal = hedgehogWorkRefusal({
    operation, onMap: map.hexes.has(hex), current: current ? { side: current.side, level } : null, side,
    maxLevel: HEDGEHOG_STANDARD_MAX_LEVEL, enemyInHex, levelChangedThisTurn: log?.[hex] === state.cursor.turn,
    localRe: 0, engineerWithin2: false,
  })
  if (refusal === 'hedgehog-once-per-turn') throw new Error('The level can change this way only once per turn')
  if (refusal !== null && refusal !== 'hedgehog-workers-required') {
    throw new Error('Choose a legal hex for this hedgehog work')
  }
  if (!unitIds.length || new Set(unitIds).size !== unitIds.length) throw new Error('Choose the distinct units doing the work')
  const workers = unitIds.map((id) => {
    const unit = scorpionStationaryCombatWorker(state, side, id)
    if (!unit) throw new Error('Hedgehog work requires eligible stationary units in Combat Mode')
    return unit
  })
  const local = workers.every((unit) => unit.hex === hex && !unit.disorganized) &&
    workers.reduce((re, unit) => re + unit.printedRe - unit.stepsLost, 0) >= 1
  if (!local && (workers.length !== 1 || !scorpionCanEngineerAt(state, side, unitIds[0]!, hex, map))) {
    throw new Error('Choose one local RE or an Engineer-Capable unit within two hexes')
  }
  const cost = hedgehogWorkTokenCost(operation)
  if (totalTokens(payments) !== cost) throw new Error(`Hedgehog work requires exactly ${cost}T`)
  const payment = payments.length ? scorpionSpPayment(state, side, map, rail) : undefined
  payment?.spend(payments, ({ dumpId }) => workers.every((unit) => payment.canUse(unit, dumpId)))
  const next = (hedgehogNextLevel(operation, level) ?? 0) as 0 | 1 | 2
  return { ...state, ...payment?.settle(), moved: [...state.moved, ...unitIds],
    hedgehogs: { ...state.hedgehogs, [hex]: next === 0 ? null : { side, level: next } },
    [building ? 'hedgehogBuiltAt' : 'hedgehogReducedAt']: { ...log, [hex]: state.cursor.turn } }
}
