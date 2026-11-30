import { readFile } from 'node:fs/promises'
import { join } from 'node:path'
import { loadKirovogradScenario } from '../src/import/kirovograd-scenario.ts'
import { ttwCampaignPlayArea } from '../src/ttw/campaign/play-area-files.mjs'
import { scorpionArrivalCatalog } from '../src/import/scorpion-arrivals.ts'
import { loadScorpionFiles } from '../src/import/scorpion-files.mjs'
import { scorpionSetupHex } from '../src/import/hex-id.ts'
import { transportPoints } from '../src/match/scorpion-transport-points.ts'
import { scorpionFixedSupply } from '../src/ttw/scorpion/fixed-supply.ts'
import { sampleScorpionOpening } from './scorpion-sample-opening.mjs'
import { sampleKirovogradOpening } from './kirovograd-sample-opening.mjs'
import { sampleKirovogradReinforcements } from './kirovograd-sample-reinforcement.mjs'

const [root, scenario] = process.argv.slice(2)
if (!root || scenario && !['08', '09'].includes(scenario)) {
  throw new Error('Usage: npm run audit:scenario-import --workspace=@ocs-eastern/third-winter -- <TTW directory> [08|09]')
}
const json = async (file) => JSON.parse((await readFile(file, 'utf8')).replace(/^\uFEFF/, ''))

async function auditScorpion() {
  const loaded = await loadScorpionFiles(root, undefined, json)
  const { before, started } = sampleScorpionOpening(loaded.setup, loaded)
  const deployment = before.state.opening
  const arrivals = scorpionArrivalCatalog(loaded.arrivals, loaded.catalog.aliases)
  const missingEntries = arrivals.flatMap(({ destinations }) => destinations).filter((hex) => !loaded.map.hexes.has(hex))
  const dataTokens = (loaded.setup.markers ?? []).reduce((sum, { ref, count }) => {
    const tokens = ref === 'Supply Point' ? 4 : Number(/^Supply Ton ([1-3])T$/.exec(ref)?.[1] ?? 0)
    return sum + tokens * (count ?? 1)
  }, 0)
  const revisedSetup = loaded.setup.alertPoolCounts === 'remaining'
  const openingTokens = Object.values(deployment.dumps).reduce((sum, dump) => sum + dump.tokens, 0)
  const openingTruckPoints = (loaded.setup.markers ?? []).filter(({ ref }) => ref === 'Truck Points').map(({ at, side, count }) => {
    const hex = scorpionSetupHex(at)
    const points = Object.values(deployment.units).filter((unit) => unit.hex === hex && (!side || unit.side === side) &&
      !unit.combat && !unit.organicTruck).reduce((sum, unit) => sum + (transportPoints(loaded.catalog.definitions.get(unit.definition)) ?? 0), 0)
    return { hex, listed: count, deployed: points }
  })
  if (missingEntries.length || revisedSetup && dataTokens !== openingTokens || openingTruckPoints.some(({ listed, deployed }) => listed !== deployed)) {
    process.exitCode = 1
  }
  const isHeading = (ref) => {
    const matches = loaded.catalog.aliases.get(ref)
    return matches?.length === 1 && matches[0].kind === 'formation'
  }
  return { scenario: '08', revisedSetup, playableHexes: loaded.map.hexes.size,
    sourceGroundRows: loaded.setup.units.length, setupFormationHeadings: loaded.setup.units.filter(({ ref }) => isHeading(ref)).length,
    deployedGroundCounters: Object.keys(deployment.units).length,
    sourceArrivalEntries: loaded.arrivals.reduce((sum, { entries }) => sum + entries.length, 0),
    arrivalFormationHeadings: loaded.arrivals.flatMap(({ entries }) => entries).filter(({ ref }) => isHeading(ref)).length,
    air: deployment.pieces.filter(({ kind }) => kind === 'aircraft').length,
    openingPhase: started.state.cursor.phase, openingSide: started.state.cursor.phasing,
    stepsToChoose: deployment.lossChoices.length, availableAlertsAfterDraw: deployment.availableAlerts.length,
    arrivals: arrivals.length, missingEntries, fixedSupply: scorpionFixedSupply,
    sourceOpeningTokens: revisedSetup ? dataTokens : null, engineOpeningTokens: openingTokens, openingTruckPoints,
    scenarioAlertQuantityRows: loaded.setup.pools.alert.length, scenarioBreakdownQuantityRows: loaded.breakdownCounts?.size ?? 0,
    remnantPoolDefinitions: loaded.remnantPool?.definitions.length ?? 0, remnantCapacitySource: loaded.remnantPool?.capacity.source ?? null }
}

async function auditKirovograd() {
  const data = await loadKirovogradScenario((...parts) => json(join(root, ...parts)),
    ttwCampaignPlayArea('09-kirovograd-armor-defense'))
  const prepared = sampleKirovogradOpening(data)
  const { started, context, markerSetup } = prepared
  const fixedReinforcementWindows = sampleKirovogradReinforcements(data, prepared)
  const session = started.state
  if (session.kind !== 'playing') throw new Error('Kirovograd setup did not reach the turn')
  const { diagnostics, setup, reinforcement } = data
  const pendingOrders = reinforcement.entries.filter(({ status }) => status === 'pending')
  const pendingSetup = [...setup.unresolvedSetup, ...setup.unresolvedLosses, ...setup.missingSetupHexes,
    ...setup.outsideSetupArea, ...setup.unresolvedDraws, ...setup.pendingMarkerRows]
  if (pendingSetup.length || pendingOrders.length || diagnostics.missingTerrain.length) process.exitCode = 1
  return { scenario: '09', playableHexes: data.map.availableHexes.size, dates: data.dates, opening: data.opening,
    ground: setup.counters.length, setupFormationHeadings: setup.formationHeadings.length,
    explicitLossRows: setup.counters.filter(({ stepsLost }) => stepsLost !== undefined).length,
    freePlacements: data.placements.length, randomDraws: setup.drawOrders.length, scenarioAlertQuantityRows: data.alertPool.length,
    aircraft: data.aircraft.length, arrivals: reinforcement.entries.length, arrivalFormationHeadings: reinforcement.formationHeadings.length,
    objectives: { sources: data.victory.sources.length, bands: data.victory.bands.length }, pendingSetup, pendingOrders,
    missingTerrain: diagnostics.missingTerrain, unresolvedCrossings: diagnostics.unresolvedCrossings,
    provisionalRivers: diagnostics.provisionalRivers.length,
    openingSession: { revision: started.revision, initialPlacements: data.placements.length, drawnAlerts: session.setupDraws.length,
      remainingAlerts: context.setupPlan.pools['09:axis:alert'].counterIds.filter((id) => session.turn.counters[id].location.kind === 'available').length,
      reinforcementBindings: context.turn.reinforcement.bindings.size, weather: session.turn.weather,
      rngDrawCount: session.turn.rng.drawCount, pendingMarkerKinds: [...new Set(markerSetup.map(({ ref }) => ref))] }, fixedReinforcementWindows }
}

const report = await Promise.all([...(scenario === '09' ? [] : [auditScorpion()]), ...(scenario === '08' ? [] : [auditKirovograd()])])
console.log(JSON.stringify(report, null, 2))
