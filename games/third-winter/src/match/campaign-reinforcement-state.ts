import type { InternalStocks } from '@ocs-eastern/series/internal-stocks'
import type { ReinforcementSegment } from '@ocs-eastern/series/reinforcement'
import { emptyTtwReplacementHoldings, type TtwReplacementHoldings } from '../ttw/campaign/rebuild.ts'
import type { DiceRoll, RngState, Side } from '@ocs-eastern/series/state-types'
import type { Phase } from '@ocs-eastern/series/turn'
import type { CampaignArrivalSite } from '../ttw/campaign/arrival-sites.ts'
import type { CampaignReinforcementSchedule } from '../ttw/campaign/reinforcement.ts'
import type { CampaignReinforcementDate } from '../ttw/campaign/reinforcement-timing.ts'
import type { CampaignConsolidationBoard, CampaignConsolidationResult, ConsolidateCampaignUnits } from './campaign-consolidation.ts'
import type { ExchangeCampaignFormationUnit } from './campaign-formation-exchange.ts'
import type { CampaignRebuildBoard, CampaignRebuildResult, RebuildCampaignUnit } from './campaign-rebuild.ts'
import type { ApplyCampaignSpecialReplacement, CampaignSpecialRebuildResult } from './campaign-special-replacement.ts'

export interface CampaignSupplyPool {
  kind: 'axis-cities' | 'axis-hq' | 'soviet-supply'
  tokens: number
}

export type CampaignSupplyAward = { dice: DiceRoll | null; pools: readonly CampaignSupplyPool[]; grossTokens: number } & (
  | { status: 'awaiting-placement'; withheldTokens: number; tokensToPlace: number }
  | { status: 'deduction-pending'; requiredTokens: number }
)

export interface CampaignSupplyPlacementPlan {
  pool: CampaignSupplyPool['kind']
  tokens: number
  /** Player may allocate a withdrawal deduction across these pools; tokens is their gross ceiling. */
  flexibleTokens?: boolean
  sites: readonly { hex: string; side: Side; minTokens?: number; maxTokens: number }[]
}

export interface CampaignSupplyPlacement {
  pool: CampaignSupplyPool['kind']
  hex: string
  tokens: number
}

export interface CampaignReplacementAward {
  pax: number
  air: number
  eq: readonly number[]
  ally: number
  special: boolean
}

export type CampaignSpecialReplacement = 'artillery' | 'assault' | 'flak' | 'aa' | 'hedgehog' | 'hq' | 'pontoon' | 'alert' | 'tiger'
export type CampaignReinforcementCheck = 'supply' | 'replacements' | 'special-replacement'
export interface CampaignReinforcementRoll {
  check: CampaignReinforcementCheck
  side: Side
  turn: number
  phase: Phase
  segment: ReinforcementSegment
  step: 'roll-supply' | 'roll-replacements' | 'roll-special-replacement'
  dice: DiceRoll
  before: number
  after: number
}

export interface CampaignCounter {
  definition: string
  kind: 'land' | 'hq' | 'transport' | 'aircraft' | 'air-army-hq' | 'luftflotte-hq'
  side: Side
  location: { kind: 'map'; hex: string } | { kind: 'box'; box: string } | { kind: 'breakout-return'; turn: number }
    | { kind: 'available' | 'dead-pile' | 'withdrawn' | 'consolidated' }
  active?: boolean
  currentRe?: number
  stepsLost?: number
  /** Scenario Book p.62: inclusive last game turn in which this aircraft may sortie. */
  availableThrough?: number
  disorganized?: boolean
  exploiting?: boolean
  fueled?: boolean
  mode?: 'combat' | 'move' | 'reserve' | 'strat'
  /** 通规 5.7b：本阶段刚释放的预备（换阶段清除）。 */
  released?: boolean
  /** Scenario release rule, e.g. TTW Scenario 9. The counter may not move while a reason is present. */
  held?: string
  outOfSupply?: boolean
  transportPoints?: number
  specialTruckExtender?: { range: number }
  transportCargoTokens?: number
  /** TTW §2.3c D：Army Group HQ 随行携带的补给 token（≤1 SP＝4 token）。 */
  carriedSupplyTokens?: number
  internalStocks?: InternalStocks
}

export interface CampaignBoardState {
  rng: RngState
  counters: Readonly<Record<string, CampaignCounter>>
  supplyDumps: Readonly<Record<Side, Readonly<Record<string, number>>>>
  /** TTW 1.7c. Debit these tokens from the next supply award for each side. */
  withdrawalSupplyDebt: Readonly<Record<Side, number>>
  /** TTW 1.7a: Pax/Ally banked from earlier reinforcement phases; Air/Eq/SR never persist. */
  replacementHoldings: Readonly<Record<Side, TtwReplacementHoldings>>
}

/** Abstract points spent in the current rebuild ring; the remainder of Pax/Ally banks at ring end. */
export interface CampaignReplacementSpent {
  pax: number
  air: number
  /** AR values of the Eq points consumed, one entry per point. */
  eq: readonly number[]
  ally: number
}

export const emptyCampaignReplacementSpent = (): CampaignReplacementSpent => ({ pax: 0, air: 0, eq: [], ally: 0 })

export const emptyCampaignReplacementHoldings = (): Record<Side, TtwReplacementHoldings> => ({
  axis: emptyTtwReplacementHoldings(),
  soviet: emptyTtwReplacementHoldings(),
})

export interface CampaignReinforcementWindow {
  settledOrders: readonly string[]
  segment: ReinforcementSegment
  supplyAward?: CampaignSupplyAward
  replacementAward?: CampaignReplacementAward
  replacementSpent?: CampaignReplacementSpent
  specialReplacements?: readonly CampaignSpecialReplacement[]
  lastConsolidation?: CampaignConsolidationResult
  lastFormationExchange?: Pick<ExchangeCampaignFormationUnit, 'fieldId' | 'replacementId'>
  lastRebuild?: CampaignRebuildResult
  lastSpecialRebuild?: CampaignSpecialRebuildResult
  /** TTW §1.7b：最近一次 "HH" 落成的工事格。 */
  lastSpecialHedgehog?: import('./campaign-special-hedgehog.ts').CampaignSpecialHedgehogResult
  rolls: readonly CampaignReinforcementRoll[]
}

export interface CampaignReinforcementState extends CampaignBoardState, CampaignReinforcementWindow {
  cursor: { turn: number; phasing: Side; phase: Phase }
  when?: CampaignReinforcementDate
}

export interface CampaignReinforcementContext {
  schedule: CampaignReinforcementSchedule
  /** Reviewed order-to-instance bindings. A source row alone never creates a copy. */
  bindings: ReadonlyMap<string, readonly string[]>
  resolveHex(printed: string): string | undefined
  arrivalSites(state: Readonly<CampaignReinforcementState>): readonly CampaignArrivalSite[]
  /** Returns the approved Supply Table result in T, with date and table modifiers applied. */
  supplyTable?(state: Readonly<CampaignReinforcementState>, diceTotal: number): readonly CampaignSupplyPool[] | undefined
  /** A scenario's fixed award uses no table roll. Undefined keeps its unresolved award blocked. */
  fixedSupply?(state: Readonly<CampaignReinforcementState>): readonly CampaignSupplyPool[] | undefined
  skipReplacementRolls?: boolean
  /** Game-specific quotas and legal locations, including an approved distribution of any withheld tokens. */
  supplyPlacementPlan?(state: Readonly<CampaignReinforcementState>): readonly CampaignSupplyPlacementPlan[] | undefined
  /** Additional cross-site rules, after canonicalization, quota checks and exact net accounting. */
  supplyPlacementRefusal?(state: Readonly<CampaignReinforcementState>, placements: readonly CampaignSupplyPlacement[]): string | undefined
  replacementTable?(state: Readonly<CampaignReinforcementState>, diceTotal: number): CampaignReplacementAward | undefined
  specialReplacementTable?(state: Readonly<CampaignReinforcementState>, face: number): readonly CampaignSpecialReplacement[] | undefined
  consolidation?: CampaignConsolidationBoard
  rebuild?: CampaignRebuildBoard
}

export type CampaignReinforcementAction =
  | { type: 'execute-scheduled-reinforcement'; orderId: string; placements?: readonly { counterId: string; hex: string }[] }
  | { type: 'complete-scheduled-reinforcements' }
  | { type: 'roll-campaign-supply' }
  | { type: 'issue-fixed-campaign-supply' }
  | { type: 'place-campaign-supply'; placements: readonly CampaignSupplyPlacement[] }
  | { type: 'roll-campaign-replacements' }
  | { type: 'roll-campaign-special-replacement' }
  | ConsolidateCampaignUnits
  | ExchangeCampaignFormationUnit
  | RebuildCampaignUnit
  | ApplyCampaignSpecialReplacement
