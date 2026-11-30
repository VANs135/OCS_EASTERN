import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  applyShipDg, applyShipHit, canNavalMoveInPhase, clearShipDgInCleanup, shipMovementBudget,
  shipNeedsSupply, shipRepairable, shipStackingVerdict, shipStepCost, shipTerrainAllowed,
} from '../src/naval/ships.ts'
import { canCarrierRefit, carrierRefitLimit, surfaceShipMayBombardCarrier } from '../src/naval/carriers.ts'

// OCS v4.3 18.1 通用海军 / OCS 18.2 航母（作品/剧本中立）。

test('18.1a/12.0 舰船与登陆艇不消耗补给', () => {
  for (const kind of ['ship', 'carrier', 'landingCraft', 'dukw', 'lst']) {
    assert.equal(shipNeedsSupply(kind), false)
  }
})

test('18.1b/4.8c 舰船堆叠：数量不限，不得与敌方舰船或敌方战斗单位同格', () => {
  assert.equal(shipStackingVerdict({}).ok, true)
  assert.equal(shipStackingVerdict({ enemyShips: true }).ok, false)
  assert.equal(shipStackingVerdict({ enemyCombatUnits: true }).ok, false)
  // 可与敌方非战斗单位和空军共存：这两个事实不进入判定。
  assert.equal(shipStackingVerdict({ enemyShips: false, enemyCombatUnits: false }).ok, true)
})

test('18.1c 舰船只能进全海域格；登陆艇可进沿海格与河口相邻格', () => {
  const sea = { isAllSeaHex: true, isCoastalHex: false, isRiverMouthAdjacent: false }
  assert.equal(shipTerrainAllowed({ kind: 'ship', ...sea }).ok, true)
  assert.equal(shipTerrainAllowed({ kind: 'ship', isAllSeaHex: false, isCoastalHex: true, isRiverMouthAdjacent: false }).ok, false)
  assert.equal(shipTerrainAllowed({ kind: 'landingCraft', isAllSeaHex: false, isCoastalHex: true, isRiverMouthAdjacent: false }).ok, true)
  assert.equal(shipTerrainAllowed({ kind: 'dukw', isAllSeaHex: false, isCoastalHex: false, isRiverMouthAdjacent: true }).ok, true)
  assert.equal(shipTerrainAllowed({ kind: 'lst', isAllSeaHex: false, isCoastalHex: false, isRiverMouthAdjacent: false }).ok, false)
})

test('18.1e 舰船在移动/反应/进击阶段均可移动，每格 1MP，无需预备标记', () => {
  assert.equal(canNavalMoveInPhase({ phase: 'movement', side: 'soviet', actingSide: 'soviet' }).ok, true)
  assert.equal(canNavalMoveInPhase({ phase: 'reaction', side: 'soviet', actingSide: 'axis' }).ok, true)
  assert.equal(canNavalMoveInPhase({ phase: 'reaction', side: 'soviet', actingSide: 'soviet' }).ok, false)
  assert.equal(canNavalMoveInPhase({ phase: 'exploitation', side: 'soviet', actingSide: 'soviet' }).ok, true)
  assert.equal(canNavalMoveInPhase({ phase: 'combat', side: 'soviet', actingSide: 'soviet' }).ok, false)
  assert.equal(shipStepCost(), 1)
})

test('18.1f 速度：普通 20、慢速 10；受损单舰转慢速，受损多舰保持原速', () => {
  assert.equal(shipMovementBudget({ speedClass: 'fast', damage: 'none' }), 20)
  assert.equal(shipMovementBudget({ speedClass: 'slow', damage: 'none' }), 10)
  assert.equal(shipMovementBudget({ speedClass: 'fast', damage: 'damaged' }), 10)
  assert.equal(shipMovementBudget({ speedClass: 'fast', damage: 'damaged', multiShip: true }), 20)
  assert.equal(shipMovementBudget({ speedClass: 'fast', damage: 'sunk' }), 0)
})

test('18.1d DG 只在清理阶段清除，且不改变印刷数值', () => {
  assert.equal(clearShipDgInCleanup({ phase: 'cleanup', dg: true }), true)
  assert.equal(clearShipDgInCleanup({ phase: 'movement', dg: true }), false)
})

test('18.3d-C 第一次 DG 只放标记，第二次 DG 转为一次命中', () => {
  const first = applyShipDg({ kind: 'ship', side: 'axis', hex: 'h', speedClass: 'fast', damage: 'none' })
  assert.equal(first.convertedToHit, false)
  assert.equal(first.ship.dg, true)
  assert.equal(first.ship.damage, 'none')

  const second = applyShipDg({ kind: 'ship', side: 'axis', hex: 'h', speedClass: 'fast', damage: 'none', dg: true })
  assert.equal(second.convertedToHit, true)
  assert.equal(second.ship.damage, 'damaged')
})

test('18.3d-A 命中：第一次翻面并附带 DG，第二次沉没；受损舰不可修理', () => {
  const first = applyShipHit({ kind: 'ship', side: 'axis', hex: 'h', speedClass: 'fast', damage: 'none' })
  assert.equal(first.sunk, false)
  assert.equal(first.ship.damage, 'damaged')
  assert.equal(first.ship.dg, true)
  assert.equal(first.dgApplied, true)

  const second = applyShipHit({ kind: 'ship', side: 'axis', hex: 'h', speedClass: 'fast', damage: 'damaged' })
  assert.equal(second.sunk, true)
  assert.equal(second.ship.damage, 'sunk')
  assert.equal(shipRepairable(), false)
})

test('18.2b 航母整备：正常按容量，受损只整备 2 架', () => {
  assert.equal(carrierRefitLimit({ damage: 'none', capacity: 5 }), 5)
  assert.equal(carrierRefitLimit({ damage: 'damaged', capacity: 5 }), 2)
  assert.equal(canCarrierRefit({ damage: 'none', capacity: 2, aircraftOnboard: 2 }).ok, true)
  assert.equal(canCarrierRefit({ damage: 'none', capacity: 2, aircraftOnboard: 3 }).ok, false)
  assert.equal(canCarrierRefit({ damage: 'damaged', capacity: 5, aircraftOnboard: 3 }).ok, false)
  assert.equal(canCarrierRefit({ damage: 'none', capacity: 2, aircraftOnboard: 2, typeAllowed: false }).ok, false)
})

test('18.2d 有非航母水面舰在射程内时，水面舰不能炮击航母；岸防火炮不受限', () => {
  assert.equal(surfaceShipMayBombardCarrier({ source: 'ship', nonCarrierSurfaceShipsInRange: true }).ok, false)
  assert.equal(surfaceShipMayBombardCarrier({ source: 'ship', nonCarrierSurfaceShipsInRange: false }).ok, true)
  assert.equal(surfaceShipMayBombardCarrier({ source: 'coastalArtillery', nonCarrierSurfaceShipsInRange: true }).ok, true)
})
