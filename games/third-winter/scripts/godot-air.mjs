import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { loadLocalScorpion } from '../desktop/local/data.mjs'
import { sampleScorpionOpening } from './scorpion-sample-opening.mjs'
import { finishScorpionAirBarrage, launchScorpionAirMission, respondScorpionAirMission,
  scorpionAirReturnOptions } from '../src/match/scorpion-air-operations.ts'
import { applyScorpionBarrage } from '../src/match/scorpion-barrage.ts'
import { settleScorpionAirfieldCapacity } from '../src/match/scorpion-airfield-barrage.ts'
import { applyScorpionDropPlan } from '../src/match/scorpion-drop-plan.ts'
import { deployScorpionGroundCounter } from '../src/import/scorpion-deployment.ts'
import { scorpionModeFace } from '../src/import/scorpion-mode-face.ts'
import { scorpionHexDistance } from '../src/import/hex-id.ts'
import { createRngState } from '@ocs-eastern/series/rng'

// 对照夹具：第三冬 08 空军任务（src/match/scorpion-air-operations.ts）。
// 覆盖：战斗机扫荡的完整空战轮转、对地空中炮击、机场炮击、破路、空运补给与地面单位空运、
// 地面/补给空投、盒外转场与机场超容选择，以及阶段/天气/机群/航程/分区/贴地射击/目标类型的拒绝路径。
// 不含：反坦克损失筛选（08 实库无 tankBuster 面，由 air_cases 的合成探针覆盖）。
const dist = fileURLToPath(new URL('../../../dist/', import.meta.url))
const [root, output = join(dist, 'godot', '08-air.json'), tables = dist] = process.argv.slice(2)
if (!root) throw new Error('请提供第三冬资料库目录，可另传输出路径和图表目录')

const seed = 19440126
const bundle = JSON.parse(await readFile(join(tables, 'godot', '08-opening-data.json'), 'utf8'))
const data = await loadLocalScorpion(resolve(root), resolve(tables))
const opening = sampleScorpionOpening(data.setup, data.assets, seed)
const base = JSON.parse(JSON.stringify(opening.started.state))

const SOVIET_BASE = 's18.07'
const SOVIET_BASE_2 = 's18.11'
const AXIS_BASE = 's13.11'
const BOMB_TARGET = 's13.05'
const FIGHTER_ID = 'air-setup:aircraft:id:2553:1'   // Sov La.5 5th Air Army
const BOMBER_ID = 'air-setup:aircraft:id:2557:1'    // Sov IL.2 5th Air Army
const TRANSPORT_ID = 'air-setup:aircraft:id:2547:1' // Sov Li.2 transport
const GROUND_ID = 'setup:land:id:2102:1'           // Sov 步行单位，移动面实际运输当量 2T
const DROP_ID = 'test:airdrop:4301:1'              // Sov 1 Gd Abn Bde，空投探针（RE1、移动面 2T）
const DROP_DEFINITION = 'land:id:4301'
const DROP_TARGET = 's18.09'                       // 开阔、无守军、非敌方初始补给源
const TRANSFER_ID = 'air-setup:aircraft:id:2543:1'  // Sov Yak.9
const AXIS_FIGHTER = 'air-setup:aircraft:id:4165:1' // Ge Bf.109G

const board = { barrage: data.board.barrage, facilityBarrage: data.board.facilityBarrage }

function forge(rngSeed, phase, patch) {
  const state = JSON.parse(JSON.stringify(base))
  state.cursor = { turn: 1, first: 'soviet', phasing: 'soviet', phase, retention: 'soviet' }
  state.rng = createRngState(rngSeed)
  state.weather = state.weather ?? {}
  state.turn.weather = { ground: 'freeze', flight: 'normal' }
  state.airMission = null
  state.airHistory = []
  state.barrage = null
  state.barrageHistory = []
  state.trainbusting = []
  state.airfieldCapacityChoice = null
  // 所有飞机先进盒外并置为 Inactive，再由各用例点名布置，避免互相干扰巡逻区。
  for (const piece of state.pieces) {
    if (piece.kind !== 'aircraft') continue
    piece.location = { kind: 'off-map-air' }
    piece.active = false
  }
  if (patch) patch(state)
  return state
}

function based(state, id, hex) {
  const piece = state.pieces.find((entry) => entry.id === id)
  if (!piece) throw new Error(`Missing aircraft ${id}`)
  piece.location = { kind: 'hex', hex }
  piece.active = true
  return piece
}

function inBox(state, id) {
  const piece = state.pieces.find((entry) => entry.id === id)
  if (!piece) throw new Error(`Missing aircraft ${id}`)
  piece.location = { kind: 'off-map-air' }
  piece.active = true
  return piece
}

function slicePiece(piece) {
  return { side: piece.side, kind: piece.kind, definition: piece.definition,
    location: piece.location, reduced: Boolean(piece.reduced), active: Boolean(piece.active) }
}

function snapshot(state) {
  const pieces = {}
  for (const piece of state.pieces) {
    if (piece.kind === 'aircraft') pieces[piece.id] = slicePiece(piece)
  }
  return { pieces, dumps: state.dumps ?? {}, airMission: state.airMission ?? null, airHistory: state.airHistory ?? [],
    ground: (state.groundActivity?.airlifted ?? []).map((id) => ({ id, hex: state.units?.[id]?.hex ?? null })),
    dropPlan: state.dropPlan ?? null, dropTrace: state.dropTrace ?? null,
    airfieldCapacityChoice: state.airfieldCapacityChoice ?? null, barrage: state.barrage ?? null,
    barrageHistory: state.barrageHistory ?? [], trainbusting: state.trainbusting ?? [],
    airBases: state.airBases.map(({ hex, side, level }) => ({ hex, side, level })), rng: state.rng }
}

function missionActor(state) {
  const mission = state.airMission
  if (!mission) return null
  if (mission.step.kind === 'return') {
    const piece = state.pieces.find((entry) => mission.returning.includes(entry.id))
    return piece?.side ?? mission.side
  }
  return mission.step.actor
}

function activeAt(state, side, base) {
  return state.pieces.filter((piece) => piece.kind === 'aircraft' && piece.side === side && piece.active &&
    (base.kind === 'hex' ? piece.location.kind === 'hex' && piece.location.hex === base.hex
      : piece.location.kind === base.kind))
}

// 单一应答策略：不弃机、攻方取第一架战斗机、守方取第一架敌机、Flak 取首个候选、
// 返航取第一个合法基地。夹具只记录这条确定性路径。
function nextResponse(state) {
  const mission = state.airMission
  if (!mission) return null
  const actor = missionActor(state)
  const step = mission.step
  if (step.kind === 'interception') return { actor, action: { type: 'respond-interception', unitId: null } }
  if (step.kind === 'combat-aborts') return { actor, action: { type: 'choose-air-aborts', unitIds: [] } }
  if (step.kind === 'pick-attacker') {
    const fighters = activeAt(state, actor, mission.target).filter((piece) =>
      (data.assets.catalog.definitions.get(piece.definition).source.abilities ?? []).includes('interception'))
    if (!fighters.length) throw new Error('No fighter available to attack')
    return { actor, action: { type: 'choose-air-combat-unit', unitId: fighters[0].id } }
  }
  if (step.kind === 'pick-defender') {
    const target = activeAt(state, actor, mission.target)
    if (!target.length) throw new Error('No defender available')
    return { actor, action: { type: 'choose-air-combat-unit', unitId: target[0].id } }
  }
  if (step.kind === 'flak-loss') {
    return { actor, action: { type: 'choose-flak-loss', unitId: step.candidates[0] } }
  }
  if (step.kind === 'airlift-landing') {
    return { actor, action: { type: 'choose-airlift-landing', unitIds: [step.candidates[0]] } }
  }
  if (step.kind === 'airdrop-cargo') {
    const drop = step.options.find(({ choice }) => choice === 'drop') ?? step.options[0]
    return { actor, action: { type: 'choose-airdrop-cargo', disposition: drop.choice } }
  }
  if (step.kind === 'return') {
    const id = mission.returning[0]
    const options = scorpionAirReturnOptions(state, actor, id, data.assets)
    if (!options.length) throw new Error(`No return base for ${id}`)
    return { actor, action: { type: 'return-aircraft', unitId: id, base: options[0] } }
  }
  return null
}

function fire(state, actor, action) {
  return finishScorpionAirBarrage(applyScorpionBarrage(state, actor, action, data.assets, board.barrage))
}

// 把一次任务从宣告推到结束：空战与返航走应答策略，炮击步交给被炮击方选地形与损失。
function run(caseState, actor, actions, steps, actors) {
  let state = caseState
  for (let guard = 0; guard < 24; guard += 1) {
    if (state.barrage) {
      const terrain = data.assets.map.hexes.get(state.barrage.target).terrains[0]
      const defender = state.barrage.defender
      const terrainAction = { type: 'choose-barrage-terrain', terrain }
      state = fire(state, defender, terrainAction)
      actions.push(terrainAction)
      steps.push({ after: snapshot(state) })
      actors.push(defender)
      if (state.barrage?.lossesDue > 0) {
        const allocation = []
        let remainder = state.barrage.lossesDue
        for (const [id, unit] of Object.entries(state.units)) {
          if (remainder <= 0) break
          if (!unit.combat || unit.side !== defender || unit.hex !== state.barrage.target) continue
          allocation.push({ unitId: id, steps: 1 })
          remainder -= 1
        }
        const lossAction = { type: 'assign-barrage-loss', allocation }
        state = fire(state, defender, lossAction)
        actions.push(lossAction)
        steps.push({ after: snapshot(state) })
        actors.push(defender)
      }
      continue
    }
    if (!state.airMission) break
    const response = nextResponse(state)
    if (!response) throw new Error(`Unhandled air step ${state.airMission.step.kind}`)
    state = respondScorpionAirMission(state, response.actor, response.action, data.assets, board)
    actions.push(response.action)
    steps.push({ after: snapshot(state) })
    actors.push(response.actor)
  }
  if (state.airMission) throw new Error(`Air mission did not close: ${state.airMission.step.kind}`)
  return state
}

function rejectCode(message) {
  if (/Air mission is unavailable in the current segment/.test(message)) return 'air_mission_phase'
  if (/Flight conditions prohibit/.test(message)) return 'air_weather'
  if (/Choose a legal mission and aircraft stack/.test(message)) return 'air_mission_stack'
  if (/Fighter sweep requires/.test(message)) return 'air_sweep_target'
  if (/Base transfer or transport requires/.test(message)) return 'air_transfer_target'
  if (/Choose unused active friendly aircraft/.test(message)) return 'air_aircraft'
  if (/Aircraft is out of range/.test(message)) return 'air_range'
  if (/Aircraft is ineligible for this mission/.test(message)) return 'air_aircraft'
  if (/outside the Soviet Air Army sector/.test(message)) return 'ttw:scenario-8:p53'
  if (/Different Soviet Air Armies/.test(message)) return 'ttw:3.2d'
  if (/Hip Shoot requires/.test(message)) return 'air_barrage_hip'
  if (/An air barrage needs at least one barrage point/.test(message)) return 'air_barrage_strength'
  if (/Choose a scenario turn at least two turns ahead/.test(message)) return 'airdrop_plan_turn'
  if (/Choose a legal on-map drop hex/.test(message)) return 'airdrop_target'
  if (/Ground air drop requires the eligible unmoved brigade/.test(message)) return 'airdrop_unit'
  if (/requires an adjacent friendly combat spotter/.test(message)) return 'air_barrage_spotter'
  if (/Choose a valid on-map air barrage target/.test(message)) return 'air_barrage_target'
  if (/Invalid air barrage target kind/.test(message)) return 'air_barrage_target'
  return 'air_unknown'
}

const cases = []
const aircraftDefinitions = {}
const cargoDefinition = base.units[GROUND_ID]?.definition
const cargoFaces = cargoDefinition ? { [cargoDefinition]: bundle.view.catalog.faces[cargoDefinition] } : {}
const dropDefinition = data.assets.catalog.definitions.get(DROP_DEFINITION)
if (!dropDefinition) throw new Error(`Missing drop definition ${DROP_DEFINITION}`)
const dropCombat = deployScorpionGroundCounter(dropDefinition, SOVIET_BASE, 0)
dropCombat.side = 'soviet'
const dropMove = scorpionModeFace(dropCombat, dropDefinition, 'move')
dropMove.side = 'soviet'
const dropFaces = { [DROP_DEFINITION]: { combat: dropCombat, move: dropMove } }
const dropPacketDefinition = {
  name: dropDefinition.source.name, side: 'soviet', kind: 'land', re: dropDefinition.source.re,
  sourceId: '4301', abilities: dropDefinition.source.abilities ?? [],
  moveProfile: dropCombat.mobility ? { mobility: dropCombat.mobility, allowance: dropCombat.allowance } : null,
  moveFaceProfile: dropMove.mobility ? { mobility: dropMove.mobility, allowance: dropMove.allowance } : null,
  artillery: null, artilleryMove: null, category: dropDefinition.source.category ?? null,
  railOnly: null, mustBeCity: null, hqKind: null, range: null, rangeMove: null, air: null,
  faces: { combat: null, move: null },
}

function rememberAircraft(state) {
  for (const piece of state.pieces) {
    if (piece.kind !== 'aircraft') continue
    aircraftDefinitions[piece.definition] ??= bundle.view.catalog.definitions[piece.definition]
  }
}

// 1. 战斗机扫荡：苏军 La.5 单机抹掉轴心机场上的 Bf.109G，空战轮转到一方清空后返航。
{
  const state = forge(77, 'movement', (patched) => {
    based(patched, FIGHTER_ID, SOVIET_BASE)
    based(patched, AXIS_FIGHTER, AXIS_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'fighter-sweep',
    target: { kind: 'hex', hex: AXIS_BASE }, unitIds: [FIGHTER_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'fighterSweep', description: '苏军 La.5 扫荡 s13.11：空战轮转、弃机、损失、返航',
    state, actions, steps, actors })
}

// 2. 对地空袭（无巡逻）：苏军 IL.2 轰炸 s13.05 的轴心装甲部队，Flak 后进入炮击表结算。
{
  const state = forge(78, 'movement', (patched) => {
    based(patched, BOMBER_ID, SOVIET_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'barrage', targetKind: 'units',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: [BOMBER_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'barrage', description: '苏军 IL.2 轰炸 s13.05：Flak、对地炮击、损失分配、返航',
    state, actions, steps, actors })
}

// 3. 对地空袭（有巡逻）：轴心 Bf.109G 在巡逻区内，苏军放弃拦截；Flak 修正含巡逻加成。
{
  const state = forge(79, 'movement', (patched) => {
    based(patched, BOMBER_ID, SOVIET_BASE)
    based(patched, AXIS_FIGHTER, AXIS_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'barrage', targetKind: 'units',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: [BOMBER_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'barragePatrol', description: '轴心战斗机在巡逻区：放弃拦截后的 Flak 修正与炮击',
    state, actions, steps, actors })
}

// 4. 盒外转场：Yak.9 从空军盒转场到 s18.07，正常航程内且为战斗机，落地保持 Active；
//    机场容量 5 已满，落地后给出超额选择，再由苏方选一架转为 Inactive。
{
  const state = forge(80, 'movement', (patched) => {
    inBox(patched, TRANSFER_ID)
    const five = ['air-setup:aircraft:id:2543:2', 'air-setup:aircraft:id:2545:1',
      'air-setup:aircraft:id:2545:2', 'air-setup:aircraft:id:2546:1', 'air-setup:aircraft:id:2543:3']
    for (const id of five) based(patched, id, SOVIET_BASE)
  })
  const actions = []
  const steps = []
  const actors = []
  const launchAction = { type: 'launch-air-mission', mission: 'base-transfer',
    target: { kind: 'hex', hex: SOVIET_BASE }, unitIds: [TRANSFER_ID] }
  let next = launchScorpionAirMission(state, 'soviet', launchAction, data.assets, board)
  actions.push(launchAction)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  const choiceAction = { type: 'settle-airfield-capacity', unitIds: ['air-setup:aircraft:id:2543:2'] }
  next = settleScorpionAirfieldCapacity(next, 'soviet', choiceAction.unitIds)
  actions.push(choiceAction)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  rememberAircraft(state)
  cases.push({ id: 'baseTransfer', description: '盒外 Yak.9 转场 s18.07：落地保持 Active 并触发机场超额选择',
    state, actions, steps, actors })
}

// 4b. 空运补给：Li.2 从 s18.07 装 1T，飞到 s18.11；目标机场等级 1，卸载容量 2。
{
  const state = forge(80, 'movement', (patched) => {
    based(patched, TRANSPORT_ID, SOVIET_BASE)
    if (!patched.airBases.some(({ hex, side }) => hex === SOVIET_BASE_2 && side === 'soviet')) {
      patched.airBases.push({ hex: SOVIET_BASE_2, side: 'soviet', level: 1 })
    }
    patched.dumps['soviet:hex:s18.07'] = { side: 'soviet', tokens: 2, location: 'on-map' }
  })
  const action = { type: 'launch-air-mission', mission: 'transport',
    target: { kind: 'hex', hex: SOVIET_BASE_2 }, unitIds: [TRANSPORT_ID],
    supplyTokens: 1, supplySource: { kind: 'hex', hex: SOVIET_BASE } }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'airliftSupply', description: '苏军 Li.2 空运 1T：装载、Flak、卸载、返航',
    state, actions, steps, actors })
}

// 4c. 空运卸载容量：三架 Li.2 装 3T 到等级 1 机场（卸载上限 2），选择一架留场后放行。
{
  const state = forge(80, 'movement', (patched) => {
    based(patched, TRANSPORT_ID, SOVIET_BASE)
    for (const index of [2, 3]) {
      const extra = JSON.parse(JSON.stringify(patched.pieces.find(({ id }) => id === TRANSPORT_ID)))
      extra.id = `test:airlift:${index}`
      extra.location = { kind: 'hex', hex: SOVIET_BASE }
      extra.active = true
      patched.pieces.push(extra)
    }
    if (!patched.airBases.some(({ hex, side }) => hex === SOVIET_BASE_2 && side === 'soviet')) {
      patched.airBases.push({ hex: SOVIET_BASE_2, side: 'soviet', level: 1 })
    }
    patched.dumps['soviet:hex:s18.07'] = { side: 'soviet', tokens: 3, location: 'on-map' }
  })
  const ids = [TRANSPORT_ID, 'test:airlift:2', 'test:airlift:3']
  const action = { type: 'launch-air-mission', mission: 'transport',
    target: { kind: 'hex', hex: SOVIET_BASE_2 }, unitIds: ids,
    supplyTokens: 3, supplySource: { kind: 'hex', hex: SOVIET_BASE } }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'airliftLanding', description: '三架 Li.2 空运 3T：目标卸载超容后选择一架留场',
    state, actions, steps, actors })
}

// 4d. 地面单位空运：两架 Li.2 从 s18.07 运 1 个 2T 步行单位到 s18.11，落地后进入 airlifted。
{
  const state = forge(80, 'movement', (patched) => {
    based(patched, TRANSPORT_ID, SOVIET_BASE)
    const extra = JSON.parse(JSON.stringify(patched.pieces.find(({ id }) => id === TRANSPORT_ID)))
    extra.id = 'test:airlift:2'
    extra.location = { kind: 'hex', hex: SOVIET_BASE }
    extra.active = true
    patched.pieces.push(extra)
    const ground = patched.units[GROUND_ID]
    if (!ground) throw new Error(`Missing ground cargo ${GROUND_ID}`)
    ground.hex = SOVIET_BASE
    if (!patched.airBases.some(({ hex, side }) => hex === SOVIET_BASE_2 && side === 'soviet')) {
      patched.airBases.push({ hex: SOVIET_BASE_2, side: 'soviet', level: 1 })
    }
  })
  const action = { type: 'launch-air-mission', mission: 'transport',
    target: { kind: 'hex', hex: SOVIET_BASE_2 }, unitIds: [TRANSPORT_ID, 'test:airlift:2'],
    supplyTokens: 0, supplySource: { kind: 'hex', hex: SOVIET_BASE }, cargoUnitIds: [GROUND_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'airliftGround', description: '两架 Li.2 空运 2T 步行单位：地面算子抵达 s18.11 并记入 airlifted',
    state, actions, steps, actors })
}


{
  const state = forge(81, 'combat', (patched) => based(patched, FIGHTER_ID, SOVIET_BASE))
  const action = { type: 'launch-air-mission', mission: 'fighter-sweep',
    target: { kind: 'hex', hex: AXIS_BASE }, unitIds: [FIGHTER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'combatPhase', description: '战斗阶段不能宣告空军任务', state, actions: [action], steps: [], reject: rejected })
}

// 6. 拒绝：有限飞行在反应阶段不能起飞。
{
  const state = forge(82, 'reaction', (patched) => {
    based(patched, FIGHTER_ID, SOVIET_BASE)
    based(patched, AXIS_FIGHTER, AXIS_BASE)
    patched.turn.weather.flight = 'limited'
    // 反应阶段行动方为「非 phasing」一方；轴心为 phasing 时苏军才是行动方。
    patched.cursor.phasing = 'axis'
  })
  const action = { type: 'launch-air-mission', mission: 'fighter-sweep',
    target: { kind: 'hex', hex: AXIS_BASE }, unitIds: [FIGHTER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'limitedFlight', description: '有限飞行只能在移动阶段执行普通任务', state, actions: [action], steps: [], reject: rejected })
}

// 7. 拒绝：扫荡目标没有 Active 敌机。
{
  const state = forge(83, 'movement', (patched) => {
    based(patched, FIGHTER_ID, SOVIET_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'fighter-sweep',
    target: { kind: 'hex', hex: AXIS_BASE }, unitIds: [FIGHTER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'sweepEmptyBase', description: '扫荡要求敌方机场上有 Active 敌机', state, actions: [action], steps: [], reject: rejected })
}

// 8. 拒绝：2 集团军的轰炸机不能打到 9 列以后（Q08 分区）。
{
  const state = forge(84, 'movement', (patched) => based(patched, 'air-setup:aircraft:id:2552:1', SOVIET_BASE))
  const action = { type: 'launch-air-mission', mission: 'barrage', targetKind: 'units',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: ['air-setup:aircraft:id:2552:1'] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'sectorMismatch', description: '2 集团军限 1–8 列，越界拒绝', state, actions: [action], steps: [], reject: rejected })
}

// 9. 拒绝：苏军轰炸机不能贴地射击（TTW 3.2a）。
{
  const state = forge(85, 'movement', (patched) => {
    based(patched, BOMBER_ID, SOVIET_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'hip-shoot', targetKind: 'units',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: [BOMBER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'hipShootSoviet', description: '贴地射击只许单架轴心 Ju.87 / Hs.129', state, actions: [action], steps: [], reject: rejected })
}

// 10. 拒绝：非战斗机不能执行扫荡。
{
  const state = forge(86, 'movement', (patched) => {
    based(patched, BOMBER_ID, SOVIET_BASE)
    based(patched, AXIS_FIGHTER, AXIS_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'fighter-sweep',
    target: { kind: 'hex', hex: AXIS_BASE }, unitIds: [BOMBER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'sweepBomber', description: '扫荡只能由战斗机执行（IL.2 被拒）', state, actions: [action], steps: [], reject: rejected })
}

// 11. 机场炮击：苏军 IL.2 以设施炮击表攻击轴心 s13.11 机场，机场等级与驻机损失由同一表结算。
{
  const state = forge(87, 'movement', (patched) => {
    based(patched, BOMBER_ID, SOVIET_BASE)
    based(patched, 'air-setup:aircraft:id:4172:1', AXIS_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'barrage', targetKind: 'air-base',
    target: { kind: 'hex', hex: AXIS_BASE }, unitIds: [BOMBER_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'airfieldBarrage', description: '苏军 IL.2 机场炮击 s13.11：设施表、机场损伤、驻机损失与返航',
    state, actions, steps, actors })
}

// 12. 破路：苏军 IL.2 以设施炮击表在 s13.05 放置 trainbusting 标记；同格已有标记不重复。
{
  const state = forge(88, 'movement', (patched) => {
    based(patched, BOMBER_ID, SOVIET_BASE)
  })
  const action = { type: 'launch-air-mission', mission: 'trainbusting',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: [BOMBER_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'trainbusting', description: '苏军 IL.2 破路 s13.05：设施表与 trainbusting 标记',
    state, actions, steps, actors })
}

// 13. 拒绝：机场炮击目标格没有敌方机场。
{
  const state = forge(89, 'movement', (patched) => based(patched, BOMBER_ID, SOVIET_BASE))
  const action = { type: 'launch-air-mission', mission: 'barrage', targetKind: 'air-base',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: [BOMBER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'airfieldNoBase', description: '机场炮击要求目标格有敌方机场', state, actions: [action], steps: [], reject: rejected })
}

// 14. 拒绝：破路任务不接受 targetKind。
{
  const state = forge(90, 'movement', (patched) => based(patched, BOMBER_ID, SOVIET_BASE))
  const action = { type: 'launch-air-mission', mission: 'trainbusting', targetKind: 'units',
    target: { kind: 'hex', hex: BOMB_TARGET }, unitIds: [BOMBER_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'trainbustingTargetKind', description: '破路任务不接受 targetKind', state, actions: [action], steps: [], reject: rejected })
}

// 15. 地面单位空投：苏军 1 近卫空降旅按计划投到 s18.09，两架 Li.2 运 2T；
//     先出“投放/带回/损失”处置，再由苏方选投放并逐单位/逐 T 掷跳伞表。
{
  const state = forge(91, 'movement', (patched) => {
    based(patched, TRANSPORT_ID, SOVIET_BASE)
    patched.pieces.push({ id: 'test:airdrop:transport:2', side: 'soviet', kind: 'aircraft',
      definition: 'aircraft:id:2547', location: { kind: 'hex', hex: SOVIET_BASE },
      reduced: false, active: true })
    patched.units[DROP_ID] = JSON.parse(JSON.stringify(dropCombat))
    patched.dropPlan = { unitId: DROP_ID, target: DROP_TARGET, turn: 1 }
  })
  const action = { type: 'launch-air-mission', mission: 'air-drop',
    target: { kind: 'hex', hex: DROP_TARGET }, unitIds: [TRANSPORT_ID, 'test:airdrop:transport:2'],
    supplyTokens: 0, supplySource: { kind: 'hex', hex: SOVIET_BASE }, cargoUnitIds: [DROP_ID] }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'airdropGround', description: '苏军空降旅在计划格空投：处置选择、跳伞表、落地与计划清除',
    state, actions, steps, actors })
}

// 16. 补给空投：两架 Li.2 从 s18.07 装 2T 投到 s18.09；没有地面单位时只有损失档，
//     两枚补给各自掷跳伞表，落点无守军/设施即可落地。
{
  const state = forge(92, 'movement', (patched) => {
    based(patched, TRANSPORT_ID, SOVIET_BASE)
    patched.pieces.push({ id: 'test:airdrop:transport:2', side: 'soviet', kind: 'aircraft',
      definition: 'aircraft:id:2547', location: { kind: 'hex', hex: SOVIET_BASE },
      reduced: false, active: true })
    patched.dumps['soviet:hex:s18.07'] = { side: 'soviet', tokens: 4, location: 'on-map' }
  })
  const action = { type: 'launch-air-mission', mission: 'air-drop',
    target: { kind: 'hex', hex: DROP_TARGET }, unitIds: [TRANSPORT_ID, 'test:airdrop:transport:2'],
    supplyTokens: 2, supplySource: { kind: 'hex', hex: SOVIET_BASE } }
  const actions = []
  const steps = []
  const actors = []
  let next = launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  actions.push(action)
  steps.push({ after: snapshot(next) })
  actors.push('soviet')
  run(next, 'soviet', actions, steps, actors)
  rememberAircraft(state)
  cases.push({ id: 'airdropSupply', description: '苏军 Li.2×2 空投 2T：无地面单位、逐 T 跳伞与落点补给',
    state, actions, steps, actors })
}

// 17. 拒绝：地面空投计划格与目标不符。
{
  const state = forge(93, 'movement', (patched) => {
    based(patched, TRANSPORT_ID, SOVIET_BASE)
    patched.units[DROP_ID] = JSON.parse(JSON.stringify(dropCombat))
    patched.dropPlan = { unitId: DROP_ID, target: 's18.08', turn: 1 }
  })
  const action = { type: 'launch-air-mission', mission: 'air-drop',
    target: { kind: 'hex', hex: DROP_TARGET }, unitIds: [TRANSPORT_ID],
    supplyTokens: 0, supplySource: { kind: 'hex', hex: SOVIET_BASE }, cargoUnitIds: [DROP_ID] }
  let rejected = null
  try {
    launchScorpionAirMission(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'airdropPlanTarget', description: '地面空投目标须与本回合计划格一致',
    state, actions: [action], steps: [], reject: rejected })
}

// 18. 空投计划生命周期：整备阶段规划 T3 → 延后到 T4 → 取消。
{
  const state = forge(94, 'aircraft-refit', (patched) => {
    patched.units[DROP_ID] = JSON.parse(JSON.stringify(dropCombat))
  })
  const actions = [
    { type: 'plan-air-drop', unitId: DROP_ID, target: DROP_TARGET, turn: 3 },
    { type: 'delay-air-drop' },
    { type: 'cancel-air-drop' },
  ]
  let next = state
  const steps = []
  for (const action of actions) {
    next = applyScorpionDropPlan(next, 'soviet', action, data.assets, board)
    steps.push({ after: snapshot(next) })
  }
  cases.push({ id: 'airdropPlanLifecycle', description: '苏军整备阶段规划/延后/取消 1 近卫空降旅空投',
    state, actions, steps, actors: ['soviet', 'soviet', 'soviet'] })
}

// 19. 拒绝：空投计划不足两回合提前量。
{
  const state = forge(95, 'aircraft-refit', (patched) => {
    patched.units[DROP_ID] = JSON.parse(JSON.stringify(dropCombat))
  })
  const action = { type: 'plan-air-drop', unitId: DROP_ID, target: DROP_TARGET, turn: 1 }
  let rejected = null
  try {
    applyScorpionDropPlan(state, 'soviet', action, data.assets, board)
  } catch (error) {
    rejected = { code: rejectCode(error.message), message: error.message }
  }
  cases.push({ id: 'airdropPlanTurn', description: '空投计划至少提前两回合',
    state, actions: [action], steps: [], reject: rejected })
}

const fixture = {
  version: 1, scenarioId: '08-korsun-pocket', seed, fingerprint: data.fingerprint,
  barrageTable: { columns: data.board.barrage.columns, costs: data.board.barrage.costs,
    matrix: data.board.barrage.matrix },
  facilityBarrageTable: { columns: data.board.facilityBarrage.columns, costs: data.board.facilityBarrage.costs,
    matrix: data.board.facilityBarrage.matrix },
  data: {
    view: { mapGraph: bundle.view.mapGraph, dates: bundle.view.dates, catalog: {
      definitions: { ...aircraftDefinitions, [DROP_DEFINITION]: dropPacketDefinition },
      faces: { ...cargoFaces, ...dropFaces } } },
    deployment: { airBases: bundle.deployment.airBases, controlSites: bundle.deployment.controlSites ?? {},
      frontControl: bundle.deployment.frontControl ?? {} },
  },
  cases,
}

await mkdir(dirname(resolve(output)), { recursive: true })
await writeFile(resolve(output), JSON.stringify(fixture) + '\n')
const accepted = cases.filter((entry) => !entry.reject).length
const rejected = cases.length - accepted
console.log(`已导出 08 空军任务对照 · 接受 ${accepted} 例 · 拒绝 ${rejected} 例 · ${resolve(output)}`)


