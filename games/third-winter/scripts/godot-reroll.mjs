import assert from 'node:assert/strict'
import { readFile, writeFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { createRngState } from '@ocs-eastern/series/rng'
import { loadLocalScorpion } from '../desktop/local/data.mjs'
import { submitScorpionSession } from '../src/match/scorpion-session.ts'

const dist = new URL('../../../dist/', import.meta.url)
const [root] = process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录')
const data = await loadLocalScorpion(root, fileURLToPath(dist))
const read = async (name) => JSON.parse(await readFile(new URL('godot/' + name, dist), 'utf8'))
const [combat, barrage, logistics, bundle, air] = await Promise.all([
  read('08-combat.json'), read('08-barrage.json'), read('08-logistics.json'), read('08-opening-data.json'), read('08-air.json'),
])
for (const fixture of [combat, barrage, logistics, bundle, air]) assert.equal(fixture.fingerprint, data.fingerprint)
const clone = (value) => JSON.parse(JSON.stringify(value))
const slice = (s) => ({
  combat: s.combat ?? null, rng: s.rng, units: s.units, dumps: s.dumps,
  reroll: s.reroll ?? null, rerollHolder: s.rerollHolder, rerollHistory: s.rerollHistory ?? [],
  barrage: s.barrage ?? null, barrageHistory: s.barrageHistory ?? [],
  window: s.window ?? null, pax: s.pax ?? {}, supply: s.supply ?? null,
  arrival: s.arrival ?? null, pieces: s.pieces ?? [], airMission: s.airMission ?? null,
  airHistory: s.airHistory ?? [], trainbusting: s.trainbusting ?? [],
  airfieldCapacityChoice: s.airfieldCapacityChoice ?? null,
})

function run(name, state, actions, rerolls = 0) {
  let record = { state: clone(state), revision: 0, receipts: [] }
  const steps = []
  function send(actor, action) {
    const command = { id: name + ':' + steps.length, expectedRevision: record.revision, action }
    record = submitScorpionSession(record, actor, command, data.assets, data.board).record
    steps.push({ actor, command, expected: slice(record.state) })
  }
  for (const [actor, action] of actions) {
    send(actor, action)
    while (record.state.reroll) {
      assert(steps.length < 16, name + ' 未结束重掷')
      const decision = rerolls > 0 ? 'reroll' : 'keep'
      rerolls = Math.max(0, rerolls - 1)
      send(record.state.rerollHolder, { type: 'resolve-reroll', decision })
    }
  }
  return { name, base: state, steps }
}

const row = combat.scenarios[0]
const before = row.steps.find((step) => step.step === 'defender-rating')
const roll = row.steps.find((step) => step.step === 'defender-terrain')
const combatState = {
  ...clone(row.base), combat: clone(before.combat), units: { ...clone(row.base.units), ...clone(before.units) },
  dumps: clone(before.dumps), pieces: clone(before.pieces), rerollHolder: 'soviet',
}
const combatCommand = [['axis', { ...roll.action, type: 'choose-combat-terrain' }]]
const scenarios = [
  run('keep', combatState, combatCommand), run('reroll', combatState, combatCommand, 1),
  run('twice', combatState, combatCommand, 2),
]

const fire = barrage.cases.find(({ id }) => id === 'success')
const fireActions = [['soviet', fire.actions[0]], ['axis', fire.actions[1]]]
const fireState = { ...clone(fire.state), rerollHolder: 'soviet' }
scenarios.push(run('barrage-reroll', fireState, fireActions, 1))
let halfLoss
for (let seed = 1; seed < 200; seed++) {
  const candidate = run('barrage-half-loss', { ...fireState, rng: createRngState(seed) }, fireActions)
  if (candidate.steps.some(({ expected }) => expected.reroll?.current.site.kind === 'barrage-half-loss')) {
    halfLoss = candidate
    break
  }
}
assert(halfLoss, '对照必须走过炮击半步骰')
scenarios.push(halfLoss)

const supply = {
  ...clone(row.base), rerollHolder: 'soviet',
  cursor: { ...row.base.cursor, turn: 2, phase: 'reinforcement', phasing: 'axis' },
  turn: { ...row.base.turn, number: 2 },
  window: { dice: null, variableTokens: 0, fixedTokens: 0, fixedDestinations: [], pendingAlert: null, stage: 'scheduled' },
}
supply.arrival.placed = bundle.view.arrivals.filter((item) => item.turn === 2 && item.side === 'axis').map(({ id }) => id)
assert(supply.availableAlerts.length > 0)
const supplyReroll = run('variable-supply', supply, [['axis', { type: 'finish-scheduled-arrivals' }]], 1)
assert.equal(supplyReroll.steps[0].expected.reroll.current.site.kind, 'supply')
assert(supplyReroll.steps.at(-1).expected.window.pendingAlert)
scenarios.push(supplyReroll)

const attrition = { ...clone(logistics.scenarios.find((item) => item.name === 'insufficient-stock').base), rerollHolder: 'axis' }
const direct = run('direct-attrition', attrition, [['soviet', { type: 'check-attrition' }]])
assert.equal(direct.steps[0].expected.reroll, null)
assert(direct.steps[0].expected.rng.drawCount > attrition.rng.drawCount)
scenarios.push(direct)

const capture = { ...clone(logistics.scenarios[0].base), rerollHolder: 'axis' }
capture.dumps['axis:hex:s2.13'] = { side: 'axis', location: 'on-map', tokens: 4 }
const entry = run('direct-capture', capture, [['soviet', {
  type: 'ground-move', unitId: 'tank', path: ['s2.13'], fuelDumpId: 'soviet:hex:s2.14',
}]])
assert.equal(entry.steps[0].expected.reroll, null)
assert.equal(entry.steps[0].expected.rng.drawCount, capture.rng.drawCount + 1)
scenarios.push(entry)

const airCase = air.cases.find(({ id }) => id === 'airfieldBarrage')
assert(airCase, '08-air 缺少机场炮击夹具')
const airState = { ...clone(airCase.state), rerollHolder: 'soviet' }
const airReroll = run('air-flak', airState, [['soviet', airCase.actions[0]]], 1)
assert.equal(airReroll.steps[0].expected.reroll?.current.site.kind, 'flak')
scenarios.push(airReroll)

const fighterCase = air.cases.find(({ id }) => id === 'fighterSweep')
assert(fighterCase, '08-air 缺少战斗机扫荡夹具')
const fighterState = { ...clone(fighterCase.state), rerollHolder: 'soviet' }
const fighterReroll = run('air-combat', fighterState,
  fighterCase.actions.map((action, index) => [fighterCase.actors[index], action]), 0)
assert(fighterReroll.steps.some(({ expected }) => expected.reroll?.current.site.kind === 'air-combat'))
scenarios.push(fighterReroll)

await writeFile(new URL('godot/08-reroll.json', dist), JSON.stringify({ fingerprint: data.fingerprint, scenarios }) + '\n')
console.log(scenarios.map(({ name, steps }) => [name, steps.length]))
