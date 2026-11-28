import type { CampaignArrivalSite } from '../ttw/campaign/arrival-sites.ts'
import type { Side } from '@ocs-eastern/series/state-types'
import { campaignHqClass } from '../ttw/hq-classify.ts'
import { ttwSupplyTable, ttwReplacementTable, ttwSpecialReplacementTable } from '../ttw/campaign/reinforcement-tables.ts'
import { AXIS_ARMY_HQ_SP_CAP, SOVIET_FRONT_HQ_MANDATORY_SP, TOKENS_PER_SP } from '../ttw/campaign/supply-quota.ts'
import { dnieperEdgeSupplySourcesForState } from './dnieper-edge-supply.ts'
import type { DnieperCampaignBoardsInput } from './dnieper-campaign-boards.ts'
import type { CampaignGroundMovementBoard } from './campaign-movement-board.ts'
import type { CampaignTurnState } from './campaign-turn-state.ts'
import type { CampaignReinforcementContext, CampaignSupplyPlacement, CampaignSupplyPlacementPlan } from './campaign-reinforcement-state.ts'

const AXIS_CITIES = ['Vinnitsa', 'Uman', 'Lvov', 'Odessa']
type Site = CampaignSupplyPlacementPlan['sites'][number]

/** TTW S01 p.1; TTW SR §1.7, §2.1b, §2.3b–c, §3.1b. Bind live map facts without replacing scheduled orders. */
export function dnieperReinforcementContext(input: DnieperCampaignBoardsInput,
  movement: CampaignGroundMovementBoard, state: Readonly<CampaignTurnState>,
  base: CampaignReinforcementContext): CampaignReinforcementContext {
  const resolve = (hex: string) => input.playable.resolveHex(hex)
  const valid = state.when.scenarioId === '01-dnepr-battles'
  const side = 'phasing' in state.cursor ? state.cursor.phasing : undefined
  const occupied: Record<Side, Set<string>> = { axis: new Set(), soviet: new Set() }
  for (const counter of Object.values(state.counters)) if (counter.location.kind === 'map') {
    const hex = resolve(counter.location.hex)
    if (hex) occupied[counter.side].add(hex)
  }
  const free = (hex: string, owner: Side) => !occupied[owner === 'axis' ? 'soviet' : 'axis'].has(hex)
  const controlled = (hex: string, owner: Side) => state.hexControl?.[hex] === owner && free(hex, owner)
  const edgeSources = dnieperEdgeSupplySourcesForState(input.map, state)
  // Ordinary map-edge source hexes have no persistent control ledger. Source ownership supplies that fact;
  // a recorded city owner and current enemy occupation still take precedence.
  const sovietSourceControlled = (hex: string) => free(hex, 'soviet') &&
    (state.hexControl?.[hex] ?? (edgeSources.soviet.includes(hex) ? 'soviet' : undefined)) === 'soviet'
  const cities = input.map.cities.filter(({ city }) => AXIS_CITIES.includes(city))
  // TTW Axis Player Booklet p.2: Vinnitsa requires both hexes, Odessa all hexes; Uman is one city.
  const lost = cities.filter(({ city, hexes }) => city !== 'Lvov' && hexes.length > 0 &&
    hexes.every((hex) => occupied.soviet.has(hex))).length
  // Trace is evaluated lazily, once per immutable turn snapshot and side.
  const traces = new Map<Side, ReturnType<NonNullable<CampaignGroundMovementBoard['traceSupply']>>>()
  const trace = (owner: Side) => {
    if (!traces.has(owner)) traces.set(owner, movement.traceSupply?.(state, owner))
    return traces.get(owner)
  }
  const hqs = (owner: Side) => Object.values(state.counters).flatMap((counter) => {
    if (counter.side !== owner || counter.kind !== 'hq' || counter.location.kind !== 'map') return []
    const definition = input.catalog.definitions.get(counter.definition)
    const kind = campaignHqClass(definition?.source.hqKind, definition?.kind)
    const hex = resolve(counter.location.hex)
    return hex && free(hex, owner) ? [{ hex, kind }] : []
  })
  const citySites = () => cities.map((city) => ({ city: city.city, hexes: city.hexes.filter((hex) =>
    controlled(hex, 'axis') && trace('axis')?.hasRailCargoUnloadSite(hex)) })).filter(({ hexes }) => hexes.length)
  const add = (sites: Map<string, Site>, hex: string, owner: Side, minTokens: number, maxTokens: number, additive = false) => {
    const prior = sites.get(hex)
    sites.set(hex, { hex, side: owner, minTokens: (prior?.minTokens ?? 0) + minTokens,
      maxTokens: additive ? (prior?.maxTokens ?? 0) + maxTokens : Math.max(prior?.maxTokens ?? 0, maxTokens) })
  }
  function plan(): CampaignSupplyPlacementPlan[] | undefined {
    const award = state.reinforcement?.stage === 'ordinary' ? state.reinforcement.window.supplyAward : undefined
    if (!valid || !side || award?.status !== 'awaiting-placement') return undefined
    const result: CampaignSupplyPlacementPlan[] = []
    for (const pool of award.pools) {
      const sites = new Map<string, Site>()
      const tokens = side === 'soviet' ? award.tokensToPlace : pool.tokens
      if (pool.kind === 'axis-cities') {
        const available = citySites()
        for (const { hexes } of available) for (const hex of hexes) add(sites, hex, side, 0, available.length > 1 ? 10 : tokens)
        // Axis Player Booklet p.2: the edge-source fallback is only stated when exactly one city remains.
        if (available.length === 1) for (const printed of edgeSources.axis) {
          const hex = resolve(printed)
          if (hex && free(hex, side)) add(sites, hex, side, 0, tokens)
        }
      } else {
        for (const hq of hqs(side)) {
          if (side === 'axis' && hq.kind === 'army') add(sites, hq.hex, side, 0, AXIS_ARMY_HQ_SP_CAP * TOKENS_PER_SP, true)
          if (side === 'axis' && hq.kind === 'army-group') add(sites, hq.hex, side, 0, tokens)
          // TTW SR §3.1b: 2 SP per Front HQ even when stacked; a short award never reduces the quota silently.
          if (side === 'soviet' && hq.kind === 'front') add(sites, hq.hex, side,
            SOVIET_FRONT_HQ_MANDATORY_SP * TOKENS_PER_SP, Math.max(tokens, SOVIET_FRONT_HQ_MANDATORY_SP * TOKENS_PER_SP))
        }
        // TTW SR §2.1b/§3.1b: each friendly, trace-supplied map airbase can receive 1T or 2T.
        for (const airbase of state.airBases ?? []) {
          const hex = resolve(airbase.hex)
          if (hex && airbase.side === side && (airbase.level > 0 || airbase.strip) && free(hex, side) &&
            trace(side)?.network.hasTrace(hex, 'truck')) add(sites, hex, side, 0, 2, true)
        }
        if (side === 'soviet') {
          // Soviet Player Booklet p.2; Living SR §3.1b corrects Rovno to A25.35.
          for (const printed of ['B59.10', 'B5.24']) {
            const hex = resolve(printed)
            if (hex && controlled(hex, side) && trace(side)?.hasRailCargoUnloadSite(hex)) add(sites, hex, side, 0, tokens)
          }
          for (const [printed, date] of [['B16.35', '1943-09-26'], ['B2.35', '1943-10-08'],
            ['A50.34', '1944-01-01'], ['A25.35', '1944-02-05']] as const) {
            const hex = resolve(printed)
            if (hex && state.when.date >= date && sovietSourceControlled(hex)) add(sites, hex, side, 0, tokens)
          }
          if (state.when.date >= '1944-01-08') for (const edge of input.map.openEdges) {
            if (!/^D\d+\.0$/.test(edge.hex) || (!edge.road && !edge.rail)) continue
            const hex = resolve(edge.hex)
            if (hex && sovietSourceControlled(hex)) add(sites, hex, side, 0, tokens)
          }
        }
      }
      result.push({ pool: pool.kind, tokens, ...(side === 'axis' && award.withheldTokens > 0 ? { flexibleTokens: true } : {}),
        sites: [...sites.values()].sort((a, b) => a.hex.localeCompare(b.hex)) })
    }
    return result
  }
  function refusal(_active: unknown, placements: readonly CampaignSupplyPlacement[]) {
    if (side !== 'axis') return undefined
    const available = citySites()
    const placed = placements.filter(({ pool }) => pool === 'axis-cities')
    const total = placed.reduce((sum, entry) => sum + entry.tokens, 0)
    if (!total) return undefined
    if (available.length === 0) return 'TTW Axis Booklet p.2: no available supply city; a ruling is required'
    if (available.length > 1) {
      const totals = available.map(({ hexes }) => placed.filter(({ hex }) => hexes.includes(hex))
        .reduce((sum, entry) => sum + entry.tokens, 0)).filter((amount) => amount > 0)
      if (totals.length !== 2 || totals[0] !== totals[1]) return 'TTW Axis Booklet p.2: divide city supply evenly between exactly two cities'
    }
    return undefined
  }
  return { ...base,
    arrivalSites: (): CampaignArrivalSite[] => {
      if (!valid) return []
      const result: CampaignArrivalSite[] = []
      for (const owner of ['axis', 'soviet'] as const) {
        for (const hq of hqs(owner)) {
          if (owner === 'soviet' && hq.kind === 'front') result.push({ kind: 'front-hq', side: owner, hex: hq.hex })
          if (owner === 'axis' && (hq.kind === 'army' || hq.kind === 'army-group')) result.push({
            kind: hq.kind === 'army' ? 'army-hq' : 'army-group-hq', side: owner, hex: hq.hex,
            detrainable: trace(owner)?.hasRailCargoUnloadSite(hq.hex) === true })
        }
        for (const airbase of state.airBases ?? []) {
          const hex = resolve(airbase.hex)
          if (hex && airbase.side === owner && free(hex, owner)) result.push({
            kind: 'airbase', hex, side: owner, level: airbase.level,
            inTrace: trace(owner)?.network.hasTrace(hex, 'truck') === true })
        }
      }
      return result
    },
    // Scenario configuration cannot accidentally inherit a fixed-supply/skip-table small scenario.
    fixedSupply: undefined, skipReplacementRolls: false,
    supplyTable: (active, total) => {
      if (!valid || !side || active.when?.date !== state.when.date) return undefined
      const row = ttwSupplyTable(side, total, Number(state.when.date.slice(0, 4)), lost)
      if (!row) return undefined
      return 'sovietSp' in row ? [{ kind: 'soviet-supply', tokens: row.sovietSp * TOKENS_PER_SP }]
        : [{ kind: 'axis-cities', tokens: row.citiesSp * TOKENS_PER_SP }, { kind: 'axis-hq', tokens: row.headquartersSp * TOKENS_PER_SP }]
    },
    supplyPlacementPlan: plan, supplyPlacementRefusal: refusal,
    replacementTable: (active, total) => valid && side && active.when?.date === state.when.date ? ttwReplacementTable(side, total) : undefined,
    specialReplacementTable: (active, face) => valid && side && active.when?.date === state.when.date ? ttwSpecialReplacementTable(side, face) : undefined,
  }
}
