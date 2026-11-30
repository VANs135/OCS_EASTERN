import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  applyLandingCraftHit, canConvertLstToPort, canLoadLandingCraft, dukwFormSwitch,
  landingCraftCountsForStacking, landingCraftMovementBudget, landingCraftMovePhases, lstPortProfile,
} from '../src/naval/landing-craft.ts'
import {
  altDiceCount, altRequiresMovementPhase, altTerrain, canAmphibiousLand, landingRequiresAlt,
  postLandingFreeFuel, postLandingMovementFactor, resolveAlt,
} from '../src/naval/amphibious.ts'
import {
  allDefendersBombedAlt, beachAssaultAttackerOption, beachAssaultOutcome, beachAssaultSupplyAllowed,
  beachAssaultTerrain, canBeachAssault, canDefenderChooseAlt, defenderAltOutcome,
} from '../src/naval/beach-assault.ts'

// OCS v4.3 18.4 登陆艇 / OCS 18.5 两栖登陆 / OCS 18.6 滩头突击。

test('18.4a-b 登陆艇不计入堆叠；慢速 10 格，DUKW 8 格；三个移动阶段可动', () => {
  assert.equal(landingCraftCountsForStacking(), false)
  assert.equal(landingCraftMovementBudget('landingCraft'), 10)
  assert.equal(landingCraftMovementBudget('lst'), 10)
  assert.equal(landingCraftMovementBudget('dukw'), 8)
  assert.deepEqual(landingCraftMovePhases(), ['movement', 'reaction', 'exploitation'])
})

test('18.4c 装载：仅港口格、容量上限、货物装载前未移动', () => {
  const craft = { kind: 'landingCraft', points: 3 }
  assert.equal(canLoadLandingCraft({ craft, cargoT: 3, inPortHex: true }).ok, true)
  assert.equal(canLoadLandingCraft({ craft, cargoT: 4, inPortHex: true }).ok, false)
  assert.equal(canLoadLandingCraft({ craft, cargoT: 2, inPortHex: false }).ok, false)
  assert.equal(canLoadLandingCraft({ craft, cargoT: 2, inPortHex: true, cargoMoved: true }).ok, false)
})

test('18.4e DUKW 双形态：运输点形态只装 SP，装/卸 2MP；形态切换 ALT 与 MA 变化', () => {
  assert.equal(canLoadLandingCraft({
    craft: { kind: 'dukw', points: 2, transportForm: 'transportPoint' }, cargoT: 1, cargoKind: 'unit', inPortHex: true,
  }).ok, false)
  assert.equal(canLoadLandingCraft({
    craft: { kind: 'dukw', points: 2, transportForm: 'transportPoint' }, cargoT: 1, cargoKind: 'sp', inPortHex: true,
  }).ok, true)

  const toPoint = dukwFormSwitch({ to: 'transportPoint', remainingMa: 5 })
  assert.equal(toPoint.requiresAlt, true)
  assert.equal(toPoint.endsMovement, true)
  assert.equal(toPoint.remainingMa, 15)
  assert.equal(toPoint.mayReuseCargoAltRoll, true)

  const toCraft = dukwFormSwitch({ to: 'landingCraft', remainingMa: 24 })
  assert.equal(toCraft.requiresAlt, false)
  assert.equal(toCraft.remainingMa, 8)
  const rounded = dukwFormSwitch({ to: 'landingCraft', remainingMa: 8 })
  assert.equal(rounded.blank, 'dukw-ma-rounding')
})

test('18.4f LST 转港口：仅沿海/河口、ALT 掷骰、同格无其他港口；1SP 补给源且不可轰炸', () => {
  assert.equal(canConvertLstToPort({ kind: 'lst', terrain: 'coastal' }).ok, true)
  assert.equal(canConvertLstToPort({ kind: 'lst', terrain: 'riverMouth' }).ok, true)
  assert.equal(canConvertLstToPort({ kind: 'lst', terrain: 'other' }).ok, false)
  assert.equal(canConvertLstToPort({ kind: 'lst', terrain: 'coastal', anotherPortInHex: true }).ok, false)
  assert.equal(canConvertLstToPort({ kind: 'landingCraft', terrain: 'coastal' }).ok, false)

  const profile = lstPortProfile()
  assert.equal(profile.printedCapacitySp, 1)
  assert.equal(profile.isSupplySource, true)
  assert.equal(profile.bombardable, false)
  assert.equal(profile.destroyOnEnemyEntry, true)
  assert.equal(profile.movable, false)
  assert.equal(profile.convertibleBack, false)
  assert.equal(profile.activeInDeploymentPhase, false)
})

test('18.3d-B 登陆艇命中：每命中损失 1 点；LST 转为降点登陆艇；同格登陆艇再 DG', () => {
  const craft = applyLandingCraftHit({ kind: 'landingCraft', hex: 'h', points: 2, capacity: 2 })
  assert.equal(craft.craft.points, 1)
  assert.equal(craft.destroyed, false)
  assert.equal(craft.dgAllLandingCraftInHex, true)

  const lst = applyLandingCraftHit({ kind: 'lst', hex: 'h', points: 2, capacity: 2 })
  assert.equal(lst.craft.kind, 'landingCraft')
  assert.equal(lst.craft.points, 1)
  assert.equal(lst.convertedFromLst, true)

  assert.equal(applyLandingCraftHit({ kind: 'landingCraft', hex: 'h', points: 1, capacity: 1 }).destroyed, true)
})

test('18.5 两栖登陆：只在无守军沿海格、移动阶段、卸载战斗单位并结束移动', () => {
  const base = {
    phase: 'movement', coastalHex: true, defended: false, cargoKind: 'unit',
    craftEndedMovement: true, postLandingMode: 'combat',
  }
  assert.equal(canAmphibiousLand(base).ok, true)
  assert.equal(canAmphibiousLand({ ...base, phase: 'reaction' }).ok, false)
  assert.equal(canAmphibiousLand({ ...base, defended: true }).ok, false)
  assert.equal(canAmphibiousLand({ ...base, coastalHex: false }).ok, false)
  assert.equal(canAmphibiousLand({ ...base, cargoKind: 'sp' }).ok, false)
  assert.equal(canAmphibiousLand({ ...base, craftEndedMovement: false }).ok, false)
  assert.equal(canAmphibiousLand({ ...base, postLandingMode: 'reserve' }).ok, false)
})

test('18.5d/g 港口容量登陆免 ALT，且可在反应/进击阶段', () => {
  assert.equal(landingRequiresAlt({ viaFriendlyPortCapacity: true }), false)
  assert.equal(landingRequiresAlt({ viaFriendlyPortCapacity: false }), true)
  assert.equal(altRequiresMovementPhase({ viaFriendlyPortCapacity: true, phase: 'reaction' }).ok, true)
  assert.equal(altRequiresMovementPhase({ viaFriendlyPortCapacity: true, phase: 'exploitation' }).ok, true)
  assert.equal(altRequiresMovementPhase({ viaFriendlyPortCapacity: false, phase: 'reaction' }).ok, false)
  assert.equal(altRequiresMovementPhase({ viaFriendlyPortCapacity: false, phase: 'movement' }).ok, true)
})

test('18.5f ALT：每个登陆格每组掷 2d6；多地形取最难需注入排序；表值可注入', () => {
  assert.equal(altDiceCount({ landingHexes: 2, groupsPerHex: 2 }), 4)
  assert.equal(altDiceCount({ landingHexes: 1, groupsPerHex: 3 }), 3)

  const unresolved = altTerrain(['clear', 'swamp'])
  assert.equal(unresolved.ok, false)
  assert.equal(unresolved.blank, 'alt-hardest-terrain')
  assert.deepEqual(altTerrain(['clear', 'swamp'], (terrains) => terrains.includes('swamp') ? 'swamp' : 'clear'),
    { ok: true, terrain: 'swamp' })
  assert.deepEqual(altTerrain(['clear']), { ok: true, terrain: 'clear' })

  assert.deepEqual(resolveAlt({ roll: 7, modifiers: 1, table: (n) => n >= 8 ? 'ok' : 'loss' }),
    { adjusted: 8, result: 'ok' })
})

test('18.5h 登陆后移动 1/2 MA 与登陆前免费燃料；未做 ALT 的港口登陆不得移动', () => {
  assert.equal(postLandingMovementFactor({ altPerformed: true }), 0.5)
  assert.equal(postLandingMovementFactor({ altPerformed: false }), 0)
  assert.equal(postLandingFreeFuel({ altPerformed: true }), true)
  assert.equal(postLandingFreeFuel({ altPerformed: false }), false)
})

test('18.6a 滩头突击：战斗阶段、全体战斗模式、同格、总 RE ≤ 3', () => {
  const base = {
    phase: 'combat',
    attackers: [{ mode: 'combat', re: 2, hex: 'h' }, { mode: 'combat', re: 1, hex: 'h' }],
  }
  assert.equal(canBeachAssault(base).ok, true)
  assert.equal(canBeachAssault({ ...base, phase: 'movement' }).ok, false)
  assert.equal(canBeachAssault({ ...base, attackers: [{ mode: 'combat', re: 2, hex: 'h' }, { mode: 'combat', re: 2, hex: 'h' }] }).ok, false)
  assert.equal(canBeachAssault({ ...base, attackers: [{ mode: 'combat', re: 1, hex: 'h' }, { mode: 'combat', re: 1, hex: 'i' }] }).ok, false)
  assert.equal(canBeachAssault({ ...base, attackers: [{ mode: 'move', re: 1, hex: 'h' }] }).ok, false)
})

test('18.6a-B/C/F 滩头突击：补给出自同格/相邻登陆艇；虚拟格边 ×1/2；选项强制步损', () => {
  assert.deepEqual(beachAssaultSupplyAllowed({ craftInHexSp: 1, craftAdjacentSp: 1 }), { ok: true, spAvailable: 2 })
  assert.equal(beachAssaultSupplyAllowed({ craftInHexSp: 0, craftAdjacentSp: 0 }).ok, false)

  assert.deepEqual(beachAssaultTerrain({}), { factor: 0.5, source: 'virtual' })
  assert.deepEqual(beachAssaultTerrain({ inHexTerrainFactor: 0.25, defenderChoice: 'inHex' }),
    { factor: 0.25, source: 'inHex' })
  assert.equal(beachAssaultAttackerOption(), 'stepLoss')
})

test('18.6a-E/G 未赶走守军则攻击单位与登陆艇全灭；成功可保留进击且不得与已登陆单位合战', () => {
  assert.deepEqual(beachAssaultOutcome({ defendersCleared: false }), {
    destroyAttackers: true, destroyLandingCraft: true, attackersMayKeepExploit: false, mayCombineWithLandedUnits: false,
  })
  assert.deepEqual(beachAssaultOutcome({ defendersCleared: true }), {
    destroyAttackers: false, destroyLandingCraft: false, attackersMayKeepExploit: true, mayCombineWithLandedUnits: false,
  })
})

test('18.6b 防御方可在掷骰/展示/付补前改选 ALT；改选后守军必毁、无登陆后移动、不耗补', () => {
  const base = { phase: 'combat', beforeDice: true, beforeUnitDisplay: true, beforeSupplyPayment: true }
  assert.equal(canDefenderChooseAlt(base).ok, true)
  assert.equal(canDefenderChooseAlt({ ...base, beforeDice: false }).ok, false)
  assert.equal(canDefenderChooseAlt({ ...base, beforeUnitDisplay: false }).ok, false)
  assert.equal(canDefenderChooseAlt({ ...base, beforeSupplyPayment: false }).ok, false)
  assert.equal(canDefenderChooseAlt({ ...base, phase: 'movement' }).ok, false)

  assert.deepEqual(defenderAltOutcome(), {
    defendersDestroyed: true, noPostLandingMovement: true, noSupplyCost: true, attackersAdvance: true,
  })
  assert.deepEqual(allDefendersBombedAlt(), { resolveAsAlt: true, noPostLandingMovement: true })
})
