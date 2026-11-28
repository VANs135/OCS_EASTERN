import assert from 'node:assert/strict'
import { mkdir, writeFile } from 'node:fs/promises'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { loadLocalScorpion } from '../desktop/local/data.mjs'
import { sampleScorpionOpening } from './scorpion-sample-opening.mjs'
import { deployScorpionGroundCounter } from '../src/import/scorpion-deployment.ts'
import { submitScorpionSession } from '../src/match/scorpion-session.ts'
import { scorpionSupplyDecision } from '../src/match/scorpion-supply-phase.ts'

const dist = fileURLToPath(new URL('../../../dist/', import.meta.url))
const [root, output = join(dist, 'godot', '08-logistics.json'), tables = dist] = process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录，可另传输出路径和图表目录')
const data = await loadLocalScorpion(resolve(root), resolve(tables))
const clone = (value) => JSON.parse(JSON.stringify(value))
const started = sampleScorpionOpening(data.setup, data.assets, 19440126).started.state
const ORIGIN = 's1.14', TARGET = 's2.14'
const dump = (tokens) => ({ side: 'soviet', location: 'on-map', tokens })
function deploy(key, hex) {
  const definition = data.assets.catalog.definitions.get(key)
  if (!definition) throw new Error('Missing actual unit definition: ' + key)
  return deployScorpionGroundCounter(definition, hex, 0)
}
function base(phase = 'movement') {
  const state = clone(started)
  Object.assign(state, { combat: null, capture: null, rerollHolder: null, reroll: undefined,
    overrunMarch: null, groundCaptureMove: null, moved: [], combatTargets: [], combatAttackers: [],
    barrageHistory: [], airHistory: [], dumps: {}, units: {}, airBases: [], groundActivity: undefined })
  state.cursor = { ...state.cursor, phasing: 'soviet', phase }
  return state
}
function transportBase() {
  const state = base()
  state.units = {
    A: { ...deploy('transport:id:tp_012', ORIGIN), transportCargoTokens: 0 },
    B: { ...deploy('transport:id:tp_013', TARGET), transportCargoTokens: 0 },
    infantry: deploy('land:id:3109', TARGET),
    tank: { ...clone(Object.values(started.units).find((unit) =>
      unit.side === 'soviet' && unit.combat && unit.mobility !== 'leg' && unit.allowance > 0)),
    hex: TARGET, fueled: false },
  }
  state.dumps = { ['soviet:hex:' + ORIGIN]: dump(10), ['soviet:hex:' + TARGET]: dump(2) }
  return state
}
function stockBase(tokens = 9) {
  const state = base('supply')
  state.units = {
    division: { ...deploy('land:id:3109', ORIGIN), stepsLost: 1, internalStocks: 'exhausted' },
    other: { ...deploy('land:id:3109', ORIGIN), internalStocks: 'low' },
  }
  state.dumps = { ['soviet:hex:' + ORIGIN]: dump(tokens), ['soviet:hex:s18.07']: dump(9) }
  state.supply = { trace: {}, splits: [], fed: [], attrition: null }
  return state
}
const slice = (state) => ({
  units: state.units, dumps: state.dumps, moved: state.moved, groundActivity: state.groundActivity ?? null,
  cursor: state.cursor, rng: state.rng, supply: state.supply ?? null,
  decision: state.cursor.phase === 'supply'
    ? scorpionSupplyDecision(state, 'soviet', data.assets.map, data.board.supplyRail) : null,
})
const scenarios = []
function scenario(name, state, commands) {
  let record = { state: clone(state), revision: 0, receipts: [] }
  const steps = []
  for (const [index, row] of commands.entries()) {
    const { action, accepted = true, actor = 'soviet' } = row
    const command = { id: name + ':' + index, expectedRevision: record.revision, action }
    const before = structuredClone(record)
    let error = null, result
    try {
      result = submitScorpionSession(record, actor, command, data.assets, data.board)
    } catch (failure) {
      error = failure.message
    }
    if (accepted) {
      if (!result) throw new Error(name + ': ' + action.type + ' -> ' + error)
      record = result.record
    } else {
      assert.equal(result, undefined, name + ': unexpectedly accepted ' + action.type)
      assert.deepEqual(record, before)
    }
    steps.push({ actor, command, accepted, error, expected: slice(record.state), revision: record.revision })
  }
  scenarios.push({ name, base: clone(state), steps })
}
const key = 'soviet:hex:' + ORIGIN
scenario('transport-chain', transportBase(), [
  { action: { type: 'load-transport', unitId: 'A', tokens: 4 } },
  { action: { type: 'ground-move', unitId: 'A', path: [TARGET] } },
  { action: { type: 'unload-transport', unitId: 'A', tokens: 2 } },
  { action: { type: 'load-transport', unitId: 'B', tokens: 2 } },
  { action: { type: 'load-transport', unitId: 'B', tokens: 1 }, accepted: false },
  { action: { type: 'ground-move', unitId: 'tank', path: ['s2.13'], fuelDumpId: 'soviet:hex:' + TARGET } },
  { action: { type: 'unload-transport', unitId: 'B', tokens: 1 }, accepted: false },
])
const guards = transportBase()
scenario('transport-rejections', guards, [
  { action: { type: 'load-transport', unitId: 'A', tokens: 9 }, accepted: false },
  { action: { type: 'load-transport', unitId: 'A', tokens: 1.5 }, accepted: false },
  { action: { type: 'load-transport', unitId: 'A', tokens: -1 }, accepted: false },
  { action: { type: 'load-transport', unitId: 'A', tokens: 1 }, actor: 'axis', accepted: false },
  { action: { type: 'unload-transport', unitId: 'A', tokens: 1 }, accepted: false },
])
const exhaustedMp = transportBase()
exhaustedMp.groundActivity = { ...exhaustedMp.cursor, spent: { A: 43 }, airlifted: [], transport: { unitId: 'A', enteredHex: true } }
exhaustedMp.moved = ['A']
scenario('handling-mp', exhaustedMp, [{ action: { type: 'load-transport', unitId: 'A', tokens: 1 }, accepted: false }])
const organic = transportBase()
organic.units.organic = { ...clone(Object.values(started.units).find((unit) => unit.side === 'soviet' && unit.organicTruck)),
  hex: ORIGIN, transportCargoTokens: 4 }
scenario('organic-unload', organic, [{ action: { type: 'unload-transport', unitId: 'organic', tokens: 1 }, accepted: false }])
const phaseChanged = transportBase()
phaseChanged.cursor = { ...phaseChanged.cursor, phasing: 'axis', phase: 'reaction' }
phaseChanged.units.A.released = true
phaseChanged.dumps[key].unloaded = { turn: 1, phasing: 'soviet', phase: 'movement', tokens: 10 }
scenario('next-phase', phaseChanged, [
  { action: { type: 'load-transport', unitId: 'A', tokens: 1 } },
  { action: { type: 'ground-move', unitId: 'A', path: [TARGET] } },
])
scenario('stocks-two-single-levels', stockBase(), [
  { action: { type: 'check-attrition' }, accepted: false },
  { action: { type: 'recover-internal-stocks', unitId: 'division', payments: [{ dumpId: key, tokens: 3 }] }, accepted: false },
  { action: { type: 'recover-internal-stocks', unitId: 'division', payments: [{ dumpId: key, tokens: 4 }] } },
  { action: { type: 'check-attrition' }, accepted: false },
  { action: { type: 'recover-internal-stocks', unitId: 'division', payments: [{ dumpId: key, tokens: 4 }] } },
  { action: { type: 'check-attrition' } },
])
scenario('stocks-two-levels', stockBase(), [
  { action: { type: 'recover-internal-stocks', unitId: 'division', payments: [{ dumpId: key, tokens: 8 }] } },
  { action: { type: 'check-attrition' } },
])
const split = stockBase()
split.supply.splits = [{ formation: 'split-test', members: ['division', 'other'], anchors: ['direct:' + ORIGIN] }]
scenario('recovery-before-trace', split, [
  { action: { type: 'choose-formation-trace', formation: 'split-test', anchor: 'direct:' + ORIGIN }, accepted: false },
  { action: { type: 'feed-units', payments: [{ dumpId: key, portions: [{ unitId: 'division', re: 2 }] }] }, accepted: false },
])
const insufficient = stockBase(1)
scenario('insufficient-stock', insufficient, [{ action: { type: 'check-attrition' } }])
const duplicatePay = stockBase()
duplicatePay.dumps['soviet:hex:s1.13'] = dump(2)
duplicatePay.dumps[key] = dump(2)
scenario('multi-dump-recovery', duplicatePay, [
  { action: { type: 'recover-internal-stocks', unitId: 'division',
    payments: [{ dumpId: key, tokens: 2 }, { dumpId: 'soviet:hex:s1.13', tokens: 2 }] } },
])
const legacy = transportBase()
legacy.airHistory = [{ ...legacy.cursor, side: 'soviet', kind: 'transport', target: { kind: 'hex', hex: TARGET },
  airlift: { unloading: { delivered: 2 } } }]
legacy.dumps['soviet:hex:' + TARGET] = dump(4)
scenario('legacy-delivery-stamp', legacy, [
  { action: { type: 'load-transport', unitId: 'B', tokens: 3 }, accepted: false },
  { action: { type: 'load-transport', unitId: 'B', tokens: 2 } },
])
const emptyHex = transportBase()
emptyHex.dumps[key] = dump(0)
emptyHex.units.A.transportCargoTokens = 2
scenario('unload-empty-hex', emptyHex, [
  { action: { type: 'unload-transport', unitId: 'A', tokens: 1 }, accepted: false },
])
const baseOnly = clone(emptyHex)
baseOnly.airBases = [{ side: 'soviet', hex: ORIGIN, level: 1 }]
scenario('unload-at-airbase', baseOnly, [{ action: { type: 'unload-transport', unitId: 'A', tokens: 2 } }])
const exactMp = transportBase()
exactMp.groundActivity = { turn: 1, phasing: 'soviet', phase: 'movement',
  spent: { A: 40 }, airlifted: [], transport: { unitId: 'A', enteredHex: true } }
exactMp.moved = ['A']
scenario('exact-mp', exactMp, [
  { action: { type: 'load-transport', unitId: 'A', tokens: 1 } },
  { action: { type: 'ground-move', unitId: 'A', path: [TARGET] }, accepted: false },
])
const dg = transportBase()
dg.units.A.disorganized = true
dg.groundActivity = { turn: 1, phasing: 'soviet', phase: 'movement',
  spent: { A: 20 }, airlifted: [], transport: { unitId: 'A', enteredHex: false } }
dg.moved = ['A']
scenario('dg-budget', dg, [{ action: { type: 'load-transport', unitId: 'A', tokens: 1 }, accepted: false }])
const pausedFuel = transportBase()
pausedFuel.units.tank.hex = TARGET
scenario('paused-transport-fuel', pausedFuel, [
  { action: { type: 'load-transport', unitId: 'A', tokens: 4 } },
  { action: { type: 'ground-move', unitId: 'A', path: [TARGET] } },
  { action: { type: 'fuel-from-paused-transport', unitId: 'tank', transportId: 'A' } },
  { action: { type: 'unload-transport', unitId: 'A', tokens: 2 } },
  { action: { type: 'ground-move', unitId: 'A', path: [ORIGIN] } },
])
scenario('same-source-payment-rows', stockBase(4), [
  { action: { type: 'recover-internal-stocks', unitId: 'division',
    payments: [{ dumpId: key, tokens: 2 }, { dumpId: key, tokens: 2 }] } },
])
scenario('same-source-overdraw', stockBase(3), [
  { action: { type: 'recover-internal-stocks', unitId: 'division',
    payments: [{ dumpId: key, tokens: 3 }, { dumpId: key, tokens: 1 }] }, accepted: false },
])
const fixture = { version: 1, scenarioId: '08-korsun-pocket', fingerprint: data.fingerprint, scenarios }
await mkdir(dirname(resolve(output)), { recursive: true })
await writeFile(resolve(output), JSON.stringify(fixture) + '\n')
console.log('已导出 08 后勤差分对照：' + scenarios.length + ' 场景 / ' +
  scenarios.reduce((sum, row) => sum + row.steps.length, 0) + ' 步；' + resolve(output))
