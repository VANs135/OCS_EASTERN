import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { join } from 'node:path'
import { test } from 'node:test'
import { createRngState } from '@ocs-eastern/series/rng'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { prepareCampaignSetup } from '../src/import/campaign-setup.ts'
import { prepareCampaignReinforcements } from '../src/import/campaign-reinforcements.ts'
import { campaignTerrain } from '../src/import/campaign-terrain.ts'
import { loadThirdWinterV2Units } from '../src/import/unit-v2.ts'
import { campaignMapInPlayArea, ttwCampaignPlayArea } from '../src/ttw/campaign/play-area-files.mjs'
import { prepareDnieperBoard } from '../src/match/dnieper-opening.ts'
import { openCampaignMatch, submitCampaignMatch } from '../src/match/campaign-match.ts'
import { dnieperCampaignBoards } from '../src/match/dnieper-campaign-boards.ts'
import { campaignReinforcementAtCursor } from '../src/match/campaign-reinforcement-phase.ts'
import { projectCampaignMatch } from '../src/view/campaign-match-view.ts'
import { ttwReplacementTable, ttwSpecialReplacementTable } from '../src/ttw/campaign/reinforcement-tables.ts'

const ROOT = 'D:/war game/OCS各作数据库/OCS第三个冬天'
const read = async (...parts) => JSON.parse((await readFile(join(ROOT, ...parts), 'utf8')).replace(/^\uFEFF/, ''))
let fixture
async function load() {
  fixture ??= (async () => {
    const [hexes, edges, catalog, setupRaw, arrivalsRaw] = await Promise.all([
      read('地图数据库', 'map_hexes.json'), read('地图数据库', 'map_edges.json'),
      loadThirdWinterV2Units((file) => read('data', file)),
      read('scenarios', '01-dnepr-battles', 'setup.json'), read('scenarios', '01-dnepr-battles', 'reinforcements.json'),
    ])
    const map = indexTtwCampaignMap(hexes, edges)
    const playable = campaignMapInPlayArea(map, ttwCampaignPlayArea('01-dnepr-battles'))
    const terrain = campaignTerrain(playable)
    const setup = prepareCampaignSetup(setupRaw, catalog.aliases, map, playable)
    const data = { map, playable, terrain, setup, setupRaw, catalog }
    const record = openCampaignMatch(prepareDnieperBoard(data), createRngState(4))
    const boards = dnieperCampaignBoards({ ...data, railheads: record.state.initialRailheadMarkers })
    const arrivals = prepareCampaignReinforcements(arrivalsRaw, catalog.aliases, map, playable)
    return { ...data, record, boards, arrivals }
  })()
  return fixture
}
function context(data) {
  return { ...data.boards, reinforcement: { schedule: data.arrivals.schedule, bindings: new Map(),
    resolveHex: (hex) => data.playable.resolveHex(hex), arrivalSites: () => [] } }
}
function atSupply(data, side, debt = 0) {
  return { ...data.record, state: { ...data.record.state,
    cursor: { first: 'soviet', phasing: side, phase: 'reinforcement' },
    withdrawalSupplyDebt: { ...data.record.state.withdrawalSupplyDebt, [side]: debt },
    reinforcement: { stage: 'ordinary', window: { segment: 'supply', settledOrders: [], rolls: [] } } } }
}
const command = (record, action, id = action.type + ':' + record.revision) =>
  ({ id, expectedRevision: record.revision, action })
const send = (record, side, action, configured) => submitCampaignMatch(record, side, command(record, action), configured).record
const supply = (pool, hex, tokens) => ({ pool, hex, tokens })
function rejectUnchanged(record, side, action, configured, message) {
  const before = structuredClone(record)
  assert.throws(() => send(record, side, action, configured), message)
  assert.deepEqual(record, before, 'rejected commands preserve board, receipts, revision and RNG')
}
const poolTokens = (record, kind) => record.state.reinforcement.window.supplyAward.pools.find((pool) => pool.kind === kind).tokens

test('TTW S01 real Soviet reinforcement reaches a Front HQ before the real Supply Table and 2 SP quotas', async () => {
  const data = await load(), configured = context(data)
  const order = data.arrivals.schedule.get(1).soviet[0]
  assert.equal(order.ref, 'Sov 193 Rifle Div')
  assert.equal(order.status, 'classified')
  const definition = data.catalog.definitions.get(order.definition)
  const id = 's01:reinforcement:193'
  configured.reinforcement.bindings.set(order.id, [id])
  const start = atSupply(data, 'soviet')
  start.state = { ...start.state,
    counters: { ...start.state.counters, [id]: { definition: order.definition, side: 'soviet', kind: 'land',
      location: { kind: 'available' }, currentRe: definition.source.re, mode: 'combat' } },
    reinforcement: { stage: 'ordinary', window: { segment: 'scheduled', settledOrders: [], rolls: [] } } }
  rejectUnchanged(start, 'soviet', { type: 'execute-scheduled-reinforcement', orderId: order.id,
    placements: [{ counterId: id, hex: 'B59.10' }] }, configured, /Illegal campaign arrival/)
  const arrived = send(start, 'soviet', { type: 'execute-scheduled-reinforcement', orderId: order.id,
    placements: [{ counterId: id, hex: 'B16.28' }] }, configured)
  assert.deepEqual(arrived.state.counters[id].location, { kind: 'map', hex: 'B16.28' })
  const ready = send(arrived, 'soviet', { type: 'complete-scheduled-reinforcements' }, configured)
  const rolled = send(ready, 'soviet', { type: 'roll-campaign-supply' }, configured)
  const award = rolled.state.reinforcement.window.supplyAward
  assert.equal(rolled.state.reinforcement.window.rolls[0].dice.total, 8)
  assert.equal(award.grossTokens, 80, 'seed 4 rolls 8: Soviet 1943 award is 20 SP')
  const active = projectCampaignMatch(rolled, 'soviet', configured).active
  const plan = active.supply.placementPlan[0]
  assert.deepEqual(plan.sites.filter((site) => site.minTokens).map(({ hex, minTokens }) => [hex, minTokens]),
    [['B16.28', 8], ['B35.17', 8], ['B53.1', 8], ['D55.9', 8]])
  assert(plan.sites.some((site) => site.hex === 'B16.35'), 'named Soviet map-edge source needs no ordinary-hex control ledger')
  assert.equal(plan.sites.some((site) => site.hex === 'B2.35'), false, 'B2.35 is not available before 8 October')
  assert.equal(projectCampaignMatch(rolled, 'axis', configured).active, null)
  const placements = [supply('soviet-supply', 'B16.28', 56), supply('soviet-supply', 'B35.17', 8),
    supply('soviet-supply', 'B53.1', 8), supply('soviet-supply', 'D55.9', 8)]
  rejectUnchanged(rolled, 'soviet', { type: 'place-campaign-supply', placements: [
    supply('soviet-supply', 'B16.28', 57), supply('soviet-supply', 'B35.17', 7), ...placements.slice(2),
  ] }, configured, /mandatory site quota/)
  rejectUnchanged(rolled, 'axis', { type: 'place-campaign-supply', placements }, configured, /not open for this side/)
  const action = { type: 'place-campaign-supply', placements }
  const accepted = submitCampaignMatch(rolled, 'soviet', command(rolled, action), configured)
  const placed = accepted.record
  assert.equal(placed.state.supplyDumps.soviet['B16.28'], (rolled.state.supplyDumps.soviet['B16.28'] ?? 0) + 56)
  assert.deepEqual(placed.state.supplyDumps.axis, rolled.state.supplyDumps.axis)
  assert.deepEqual(placed.state.rng, rolled.state.rng)
  assert.equal(placed.state.reinforcement.window.segment, 'variable-replacements')
  assert.equal(submitCampaignMatch(placed, 'soviet', command(rolled, action), configured).duplicate, true)
  rejectUnchanged(placed, 'soviet', action, configured, /not available/)
  const replaced = send(placed, 'soviet', { type: 'roll-campaign-replacements' }, configured)
  const window = replaced.state.reinforcement.window
  assert.deepEqual(window.replacementAward, ttwReplacementTable('soviet', window.rolls.at(-1).dice.total))
  if (window.replacementAward.special) {
    const special = send(replaced, 'soviet', { type: 'roll-campaign-special-replacement' }, configured)
    const end = special.state.reinforcement.window
    assert.deepEqual(end.specialReplacements, ttwSpecialReplacementTable('soviet', end.rolls.at(-1).dice.total))
    assert.equal(end.segment, 'rebuild-consolidate')
  } else assert.equal(window.segment, 'rebuild-consolidate')
})

test('TTW S01 real Axis Army HQ cap, 2T airbase cap, city split and same-ID retry', async () => {
  const data = await load(), configured = context(data)
  const rolled = send(atSupply(data, 'axis'), 'axis', { type: 'roll-campaign-supply' }, configured)
  assert.equal(poolTokens(rolled, 'axis-cities'), 20)
  const hq = poolTokens(rolled, 'axis-hq')
  assert.equal(hq, 40)
  const cities = [supply('axis-cities', 'A1.30', 10), supply('axis-cities', 'C55.5', 10)]
  const action = { type: 'place-campaign-supply', placements: [...cities,
    supply('axis-hq', 'B14.05', 12), supply('axis-hq', 'A14.22', 2), supply('axis-hq', 'A42.11', hq - 14)] }
  assert.equal(data.catalog.definitions.get(rolled.state.counters['campaign-setup:747'].definition).source.name, 'Ge HQ 8 Army')
  rejectUnchanged(rolled, 'axis', { ...action, placements: [...cities,
    supply('axis-hq', 'B14.5', 13), supply('axis-hq', 'A42.11', hq - 13)] }, configured, /site quota/)
  rejectUnchanged(rolled, 'axis', { ...action, placements: [...cities,
    supply('axis-hq', 'A14.22', 3), supply('axis-hq', 'A42.11', hq - 3)] }, configured, /site quota/)
  rejectUnchanged(rolled, 'axis', { ...action, placements: [supply('axis-cities', 'A1.30', 8),
    supply('axis-cities', 'C55.5', 8), supply('axis-cities', 'A58.1', 4), supply('axis-hq', 'A42.11', hq)] },
  configured, /exactly two cities/)
  const placed = send(rolled, 'axis', action, configured)
  assert.equal(placed.state.supplyDumps.axis['B14.5'], (rolled.state.supplyDumps.axis['B14.5'] ?? 0) + 12)
  assert.equal(placed.state.supplyDumps.axis['A14.22'], (rolled.state.supplyDumps.axis['A14.22'] ?? 0) + 2)
  assert.equal(placed.state.supplyDumps.axis['A1.30'], (rolled.state.supplyDumps.axis['A1.30'] ?? 0) + 10)
  assert.equal(submitCampaignMatch(placed, 'axis', command(rolled, action), configured).duplicate, true)
})

test('TTW S01 withdrawal deductions preserve player pool choice and exact net supply accounting', async () => {
  const data = await load(), configured = context(data)
  const rolled = send(atSupply(data, 'axis', 4), 'axis', { type: 'roll-campaign-supply' }, configured)
  const award = rolled.state.reinforcement.window.supplyAward
  assert.equal(award.withheldTokens, 4)
  assert.equal(award.tokensToPlace, award.grossTokens - 4)
  assert.equal(rolled.state.withdrawalSupplyDebt.axis, 0)
  const hq = poolTokens(rolled, 'axis-hq')
  const city = [supply('axis-cities', 'A1.30', 10), supply('axis-cities', 'C55.5', 10)]
  const action = { type: 'place-campaign-supply', placements: [...city, supply('axis-hq', 'A42.11', hq - 4)] }
  const placed = send(rolled, 'axis', action, configured)
  assert.equal(placed.state.supplyDumps.axis['A42.11'], (rolled.state.supplyDumps.axis['A42.11'] ?? 0) + hq - 4)
  rejectUnchanged(rolled, 'axis', { ...action, placements: [...city, supply('axis-hq', 'A42.11', hq)] },
    configured, /exact net total/)
  // The player can instead charge the city pool; its remaining amount still divides evenly.
  send(rolled, 'axis', { ...action, placements: [supply('axis-cities', 'A1.30', 8),
    supply('axis-cities', 'C55.5', 8), supply('axis-hq', 'A42.11', hq)] }, configured)
})

test('TTW S01 supply candidates follow current HQ, airbase ownership, date and broad-gauge city connection', async () => {
  const data = await load(), configured = context(data)
  const rolled = send(atSupply(data, 'soviet'), 'soviet', { type: 'roll-campaign-supply' }, configured)
  const snapshot = structuredClone(rolled)
  const getPlan = (record) => projectCampaignMatch(record, 'soviet', configured).active.supply.placementPlan[0].sites
  assert(getPlan(rolled).some((site) => site.hex === 'B59.10'), 'Kharkov initially has a broad-gauge supply connection')
  const blocked = { ...rolled, state: { ...rolled.state,
    railGaugeByEdge: Object.fromEntries([...data.playable.availableHexes].flatMap((hex) =>
      data.playable.neighbors(hex).filter((next) => hex < next).map((next) => [hex + '|' + next, 'standard']))),
  } }
  assert.equal(getPlan(blocked).some((site) => site.hex === 'B59.10'), false, 'a disconnected city cannot receive supply')
  const moved = { ...rolled, state: { ...rolled.state,
    counters: { ...rolled.state.counters, 'campaign-setup:709': { ...rolled.state.counters['campaign-setup:709'],
      location: { kind: 'map', hex: 'B59.10' } } },
    airBases: rolled.state.airBases.map((base) => base.hex === 'B54.32' ? { ...base, side: 'axis' } : base),
  } }
  const sites = getPlan(moved)
  assert.equal(sites.some((site) => site.hex === 'B16.28'), false)
  assert.equal(sites.find((site) => site.hex === 'B59.10').minTokens, 8)
  assert.equal(sites.some((site) => site.hex === 'B54.32'), false)
  const october = { ...rolled, state: { ...rolled.state, turn: 5, when: { ...rolled.state.when, date: '1943-10-08' } } }
  assert(getPlan(october).some((site) => site.hex === 'B2.35'), 'the edge source opens on its printed date')
  assert.deepEqual(rolled, snapshot, 'candidate queries never write the board or consume RNG')
})

test('TTW S01 short net award cannot reduce the four Front HQ minimums', async () => {
  const data = await load(), configured = context(data)
  const rolled = send(atSupply(data, 'soviet', 49), 'soviet', { type: 'roll-campaign-supply' }, configured)
  assert.equal(rolled.state.reinforcement.window.supplyAward.tokensToPlace, 31)
  rejectUnchanged(rolled, 'soviet', { type: 'place-campaign-supply', placements: [
    supply('soviet-supply', 'B16.28', 7), supply('soviet-supply', 'B35.17', 8),
    supply('soviet-supply', 'B53.1', 8), supply('soviet-supply', 'D55.9', 8),
  ] }, configured, /mandatory site quota/)
})

test('TTW S01 Axis Supply DRM counts occupied Uman, both Vinnitsa hexes, and all Odessa hexes', async () => {
  const data = await load(), configured = context(data)
  const start = atSupply(data, 'axis')
  const soviets = Object.entries(start.state.counters).filter(([, counter]) => counter.side === 'soviet' && counter.kind === 'land')
  const targetCities = data.map.cities.filter(({ city }) => ['Uman', 'Vinnitsa', 'Odessa'].includes(city))
  const targets = targetCities.flatMap(({ hexes }) => hexes)
  assert.equal(targets.length, 6)
  const counters = { ...start.state.counters }
  targets.forEach((hex, index) => {
    const [id, unit] = soviets[index]
    counters[id] = { ...unit, location: { kind: 'map', hex } }
  })
  for (const [id, unit] of Object.entries(counters)) if (unit.side === 'axis' && unit.location.kind === 'map' &&
    targets.includes(unit.location.hex)) counters[id] = { ...unit, location: { kind: 'withdrawn' } }
  const captured = { ...start, state: { ...start.state, counters } }
  const rolled = send(captured, 'axis', { type: 'roll-campaign-supply' }, configured)
  assert.equal(rolled.state.reinforcement.window.rolls[0].dice.total, 8, 'DRM does not rewrite the raw die record')
  assert.equal(poolTokens(rolled, 'axis-hq'), 36, '8 minus three occupied cities uses row 4–5')
  const vinnitsa = targetCities.find(({ city }) => city === 'Vinnitsa')
  const returned = Object.fromEntries(Object.entries(counters).map(([id, unit]) =>
    unit.side === 'soviet' && unit.location.kind === 'map' && unit.location.hex === vinnitsa.hexes[0]
      ? [id, start.state.counters[id]] : [id, unit]))
  const partial = send({ ...captured, state: { ...captured.state, counters: returned } }, 'axis', { type: 'roll-campaign-supply' }, configured)
  assert.equal(poolTokens(partial, 'axis-hq'), 40, 'one occupied Vinnitsa hex does not add a third DRM')
})

test('TTW S01 only one remaining cargo city enables map-edge fallback; no city remains unresolved', async () => {
  const data = await load(), configured = context(data)
  const rolled = send(atSupply(data, 'axis'), 'axis', { type: 'roll-campaign-supply' }, configured)
  const cityHexes = data.map.cities.filter(({ city }) => ['Uman', 'Vinnitsa', 'Odessa'].includes(city)).flatMap(({ hexes }) => hexes)
  const control = { ...rolled.state.hexControl, ...Object.fromEntries(cityHexes.map((hex) => [hex, 'soviet'])) }
  const oneCity = { ...rolled, state: { ...rolled.state, hexControl: control } }
  const projected = projectCampaignMatch(oneCity, 'axis', configured).active.supply.placementPlan.find(({ pool }) => pool === 'axis-cities')
  const edge = projected.sites.find(({ hex }) => hex !== 'A1.30')
  assert(edge, 'a real Axis map-edge supply source becomes available')
  send(oneCity, 'axis', { type: 'place-campaign-supply', placements: [
    supply('axis-cities', 'A1.30', 5), supply('axis-cities', edge.hex, 15),
    supply('axis-hq', 'A42.11', poolTokens(rolled, 'axis-hq')),
  ] }, configured)
  const noCity = { ...oneCity, state: { ...oneCity.state, hexControl: { ...control, 'A1.30': 'soviet' } } }
  const none = projectCampaignMatch(noCity, 'axis', configured).active.supply.placementPlan.find(({ pool }) => pool === 'axis-cities')
  assert.equal(none.sites.length, 0, 'the one-city fallback is not silently extended to zero cities')
  rejectUnchanged(noCity, 'axis', { type: 'place-campaign-supply', placements: [
    supply('axis-cities', edge.hex, 20), supply('axis-hq', 'A42.11', poolTokens(rolled, 'axis-hq')),
  ] }, configured, /Illegal campaign supply/)
})
